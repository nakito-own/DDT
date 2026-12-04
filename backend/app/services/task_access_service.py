"""Доступ к просмотру личной очереди задач другого пользователя."""

from __future__ import annotations

import secrets

from fastapi import HTTPException, status
from pymysql.err import IntegrityError

from app.db import get_db

_USER_COLUMNS = "id, name, display_name, username, email, avatar_version"


def queue_label(row: dict | None) -> str:
    if not row:
        return "Задачи"
    for key in ("display_name", "name", "username", "email"):
        value = (row.get(key) or "").strip()
        if value:
            return value
    return "Задачи"


def _user_payload(row: dict) -> dict:
    version = row.get("avatar_version")
    return {
        "id": row["id"],
        "name": row.get("name") or "",
        "email": row.get("email") or "",
        "display_name": row.get("display_name"),
        "avatar_version": int(version) if version is not None else None,
    }


class TaskAccessService:
    def queue_name(self, owner_id: int) -> str:
        user = self._user(owner_id)
        if user is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Пользователь не найден",
            )
        return queue_label(user)

    def can_view(self, owner_id: int, viewer_id: int) -> bool:
        if owner_id == viewer_id:
            return True
        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    """
                    SELECT 1
                    FROM task_access_grants
                    WHERE owner_id = %s AND grantee_id = %s
                    LIMIT 1
                    """,
                    (owner_id, viewer_id),
                )
                return cursor.fetchone() is not None

    def require_view(self, owner_id: int, viewer_id: int) -> None:
        if self._user(owner_id) is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Пользователь не найден",
            )
        if not self.can_view(owner_id, viewer_id):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Нет доступа к задачам",
            )

    def settings(self, owner_id: int) -> dict:
        token = self._ensure_invite(owner_id)
        return {"invite_token": token, "grants": self._grants(owner_id)}

    def grant(self, owner_id: int, grantee_id: int) -> dict:
        if grantee_id == owner_id:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Нельзя открыть доступ самому себе",
            )
        user = self._user(grantee_id)
        if user is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Пользователь не найден",
            )
        with get_db() as conn:
            with conn.cursor() as cursor:
                try:
                    cursor.execute(
                        """
                        INSERT INTO task_access_grants (owner_id, grantee_id)
                        VALUES (%s, %s)
                        """,
                        (owner_id, grantee_id),
                    )
                except IntegrityError:
                    pass
        return _user_payload(user)

    def revoke(self, owner_id: int, grantee_id: int) -> None:
        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    """
                    DELETE FROM task_access_grants
                    WHERE owner_id = %s AND grantee_id = %s
                    """,
                    (owner_id, grantee_id),
                )

    def accept_invite(self, token: str, grantee_id: int) -> dict:
        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    "SELECT owner_id FROM task_access_invites WHERE token = %s",
                    (token.strip(),),
                )
                row = cursor.fetchone()
        if not row:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Приглашение не найдено",
            )
        owner_id = int(row["owner_id"])
        if owner_id == grantee_id:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Это ваша ссылка",
            )
        self.grant(owner_id, grantee_id)
        return self._queue(owner_id)

    def list_shared_queues(self, viewer_id: int) -> list[dict]:
        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    f"""
                    SELECT u.{_USER_COLUMNS.replace(', ', ', u.')}
                    FROM task_access_grants g
                    JOIN users u ON u.id = g.owner_id
                    WHERE g.grantee_id = %s
                    ORDER BY COALESCE(NULLIF(u.display_name, ''), u.name)
                    """,
                    (viewer_id,),
                )
                rows = cursor.fetchall()
        return [self._queue_from_user(row) for row in rows]

    def _queue(self, owner_id: int) -> dict:
        user = self._user(owner_id)
        if user is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Пользователь не найден",
            )
        return self._queue_from_user(user)

    def _queue_from_user(self, row: dict) -> dict:
        payload = _user_payload(row)
        payload["owner_id"] = payload.pop("id")
        payload["name"] = queue_label(row)
        return payload

    def _grants(self, owner_id: int) -> list[dict]:
        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    f"""
                    SELECT u.{_USER_COLUMNS.replace(', ', ', u.')}
                    FROM task_access_grants g
                    JOIN users u ON u.id = g.grantee_id
                    WHERE g.owner_id = %s
                    ORDER BY COALESCE(NULLIF(u.display_name, ''), u.name)
                    """,
                    (owner_id,),
                )
                rows = cursor.fetchall()
        return [_user_payload(row) for row in rows]

    def _ensure_invite(self, owner_id: int) -> str:
        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    "SELECT token FROM task_access_invites WHERE owner_id = %s",
                    (owner_id,),
                )
                row = cursor.fetchone()
                if row:
                    return row["token"]
                token = secrets.token_urlsafe(32)[:64]
                cursor.execute(
                    """
                    INSERT INTO task_access_invites (owner_id, token)
                    VALUES (%s, %s)
                    """,
                    (owner_id, token),
                )
                return token

    def _user(self, user_id: int) -> dict | None:
        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    f"SELECT {_USER_COLUMNS} FROM users WHERE id = %s",
                    (user_id,),
                )
                return cursor.fetchone()


task_access_service = TaskAccessService()
