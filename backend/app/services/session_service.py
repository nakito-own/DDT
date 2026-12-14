import logging
import secrets
import time
from collections.abc import Callable
from dataclasses import dataclass, field
from datetime import datetime, timedelta
from threading import Lock
from typing import TypeVar

from exchangelib import Account
from exchangelib.errors import ErrorTimeoutExpired, TransportError
from app.config import settings
from app.db import get_db
from app.services.crypto_service import crypto_service
from app.services.ews_service import (
    EwsConnectionError,
    ews_service,
    server_busy_cause,
)
from app.services.user_service import UserProfile, user_service, user_profile_to_dict

logger = logging.getLogger(__name__)

T = TypeVar("T")


@dataclass
class SessionDevice:
    id: int
    device_name: str | None
    os_name: str | None
    ip_country: str | None
    logged_in_at: datetime
    is_current: bool


@dataclass
class SessionContext:
    token_hash: str
    email: str
    username: str
    password: str
    ews_server: str
    remember_me: bool
    expires_at: datetime
    user_id: int
    user: UserProfile
    ews_account_id: int | None = None
    ews_refreshed_at: datetime = field(default_factory=datetime.utcnow)
    # True when Exchange was verified in the browser extension, not from VPS.
    client_owa: bool = False


_SESSION_ROW_SQL = """
SELECT
  s.token_hash,
  s.remember_me,
  s.expires_at,
  a.id AS ews_account_id,
  a.email,
  a.username_encrypted,
  a.password_encrypted,
  a.ews_server,
  u.id AS user_id,
  u.name,
  u.username,
  u.display_name,
  u.job_title,
  u.department,
  u.phone,
  u.office_location,
  u.avatar_version,
  u.ews_account_id AS user_ews_account_id
FROM app_sessions s
JOIN ews_accounts a ON a.id = s.ews_account_id
JOIN users u ON u.email = a.email
"""


class SessionService:
    def __init__(self) -> None:
        self._lock = Lock()
        self._memory_sessions: dict[str, SessionContext] = {}
        self._cache_fresh_until: dict[str, float] = {}
        self._account_cache: dict[str, Account] = {}
        self._account_locks: dict[str, Lock] = {}
        self._account_waiters: dict[str, int] = {}
        # Emails that last authenticated via the browser OWA bridge.
        self._client_owa_emails: set[str] = set()

    def _cache_ttl(self) -> float:
        return float(max(5, settings.session_cache_ttl_seconds))

    def start(self) -> None:
        """Drop expired rows and load the remaining sessions into memory."""
        try:
            purged = self.purge_expired()
            cached = self.warm_cache()
        except Exception:
            logger.exception("Session cache warmup failed")
            return
        logger.info("Session cache ready, purged=%s cached=%s", purged, cached)

    def _expires_at(self, remember_me: bool) -> datetime:
        if remember_me:
            return datetime.utcnow() + timedelta(days=settings.ews_remember_ttl_days)
        return datetime.utcnow() + timedelta(hours=settings.ews_session_ttl_hours)

    def _upsert_account(
        self, email: str, username: str, password: str
    ) -> int:
        username_encrypted = crypto_service.encrypt(username)
        password_encrypted = crypto_service.encrypt(password)

        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    """
                    INSERT INTO ews_accounts
                      (email, username_encrypted, password_encrypted, ews_server)
                    VALUES (%s, %s, %s, %s)
                    ON DUPLICATE KEY UPDATE
                      username_encrypted = VALUES(username_encrypted),
                      password_encrypted = VALUES(password_encrypted),
                      ews_server = VALUES(ews_server),
                      updated_at = CURRENT_TIMESTAMP
                    """,
                    (
                        email,
                        username_encrypted,
                        password_encrypted,
                        settings.ews_server,
                    ),
                )
                cursor.execute(
                    "SELECT id FROM ews_accounts WHERE email = %s",
                    (email,),
                )
                row = cursor.fetchone()
                if not row:
                    raise RuntimeError("Failed to persist EWS account")
                return row["id"]

    def _insert_db_session(
        self,
        token_hash: str,
        ews_account_id: int,
        remember_me: bool,
        expires_at: datetime,
        device_name: str | None,
        os_name: str | None,
        ip_country: str | None,
    ) -> None:
        """Insert one more live session. Other devices of this account stay signed in."""
        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    """
                    INSERT INTO app_sessions
                      (
                        token_hash,
                        ews_account_id,
                        remember_me,
                        expires_at,
                        device_name,
                        os_name,
                        ip_country
                      )
                    VALUES (%s, %s, %s, %s, %s, %s, %s)
                    """,
                    (
                        token_hash,
                        ews_account_id,
                        remember_me,
                        expires_at,
                        device_name,
                        os_name,
                        ip_country,
                    ),
                )

    def _sync_user_profile(
        self, account: Account, ews_account_id: int, username: str
    ) -> UserProfile:
        exchange_profile = ews_service.get_user_profile(account)
        return user_service.upsert_from_exchange(
            email=exchange_profile.email,
            display_name=exchange_profile.display_name,
            job_title=exchange_profile.job_title,
            department=exchange_profile.department,
            phone=exchange_profile.phone,
            office_location=exchange_profile.office_location,
            ews_account_id=ews_account_id,
            username=username,
        )

    def create_session(
        self,
        username: str,
        password: str,
        email: str,
        remember_me: bool,
        device_name: str | None = None,
        os_name: str | None = None,
        ip_country: str | None = None,
    ) -> tuple[str, SessionContext]:
        account = ews_service.connect_account(username, password, email)

        ews_account_id = self._upsert_account(email, username, password)
        user = self._sync_user_profile(account, ews_account_id, username)

        token = secrets.token_urlsafe(32)
        token_hash = crypto_service.hash_token(token)
        expires_at = self._expires_at(remember_me)

        self._insert_db_session(
            token_hash,
            ews_account_id,
            remember_me,
            expires_at,
            device_name,
            os_name,
            ip_country,
        )

        context = SessionContext(
            token_hash=token_hash,
            email=email,
            username=username,
            password=password,
            ews_server=settings.ews_server,
            remember_me=remember_me,
            expires_at=expires_at,
            ews_account_id=ews_account_id,
            user_id=user.id,
            user=user,
            ews_refreshed_at=datetime.utcnow(),
        )

        self._remember(context)
        with self._lock:
            self._account_cache[token_hash] = account
            self._client_owa_emails.discard(email.lower())

        return token, context

    def create_session_client_owa(
        self,
        username: str,
        password: str,
        email: str,
        remember_me: bool,
        device_name: str | None = None,
        os_name: str | None = None,
        ip_country: str | None = None,
    ) -> tuple[str, SessionContext]:
        """Create an app session after the browser extension verified OWA login.

        Does not call Exchange from the VPS. Credentials are still stored for
        optional server-side workers if EWS becomes reachable again.
        """
        ews_account_id = self._upsert_account(email, username, password)
        display_name = username or email.split("@", 1)[0]
        user = user_service.upsert_from_exchange(
            email=email,
            display_name=display_name,
            ews_account_id=ews_account_id,
            username=username,
        )

        token = secrets.token_urlsafe(32)
        token_hash = crypto_service.hash_token(token)
        expires_at = self._expires_at(remember_me)

        self._insert_db_session(
            token_hash,
            ews_account_id,
            remember_me,
            expires_at,
            device_name,
            os_name,
            ip_country,
        )

        context = SessionContext(
            token_hash=token_hash,
            email=email,
            username=username,
            password=password,
            ews_server=settings.ews_server,
            remember_me=remember_me,
            expires_at=expires_at,
            ews_account_id=ews_account_id,
            user_id=user.id,
            user=user,
            ews_refreshed_at=datetime.utcnow(),
            client_owa=True,
        )
        with self._lock:
            self._client_owa_emails.add(email.lower())
        self._remember(context)
        return token, context

    def _context_from_row(self, row: dict) -> SessionContext | None:
        expires_at = row["expires_at"]
        if expires_at < datetime.utcnow():
            return None
        try:
            username = crypto_service.decrypt(row["username_encrypted"])
            password = crypto_service.decrypt(row["password_encrypted"])
        except Exception:
            logger.warning(
                "Skipping session %s: stored credentials cannot be decrypted",
                row["token_hash"][:8],
            )
            return None
        user = UserProfile(
            id=row["user_id"],
            name=row["name"],
            email=row["email"],
            username=row.get("username"),
            display_name=row.get("display_name"),
            job_title=row.get("job_title"),
            department=row.get("department"),
            phone=row.get("phone"),
            office_location=row.get("office_location"),
            avatar_version=row.get("avatar_version"),
            ews_account_id=row.get("user_ews_account_id"),
        )
        email = row["email"]
        with self._lock:
            client_owa = email.lower() in self._client_owa_emails
        return SessionContext(
            token_hash=row["token_hash"],
            email=email,
            username=username,
            password=password,
            ews_server=row["ews_server"],
            remember_me=bool(row["remember_me"]),
            expires_at=expires_at,
            ews_account_id=row["ews_account_id"],
            user_id=user.id,
            user=user,
            ews_refreshed_at=datetime.utcnow(),
            client_owa=client_owa,
        )

    def _load_db_session(self, token_hash: str) -> SessionContext | None:
        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    f"{_SESSION_ROW_SQL} WHERE s.token_hash = %s",
                    (token_hash,),
                )
                row = cursor.fetchone()

        if not row:
            return None

        if row["expires_at"] < datetime.utcnow():
            self.delete_session(token_hash)
            return None
        return self._context_from_row(row)

    def _remember(self, context: SessionContext) -> None:
        with self._lock:
            self._memory_sessions[context.token_hash] = context
            self._cache_fresh_until[context.token_hash] = (
                time.monotonic() + self._cache_ttl()
            )

    def warm_cache(self) -> int:
        now = datetime.utcnow()
        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    f"{_SESSION_ROW_SQL} WHERE s.expires_at >= %s",
                    (now,),
                )
                rows = cursor.fetchall()

        cached = 0
        for row in rows:
            if row["expires_at"] < now:
                self.delete_session(row["token_hash"])
                continue
            context = self._context_from_row(row)
            if context is None:
                continue
            self._remember(context)
            cached += 1
        return cached

    def purge_expired(self) -> int:
        now = datetime.utcnow()
        with self._lock:
            stale = [
                token_hash
                for token_hash, context in self._memory_sessions.items()
                if context.expires_at < now
            ]
        for token_hash in stale:
            self.delete_session(token_hash)

        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    "DELETE FROM app_sessions WHERE expires_at < %s",
                    (now,),
                )
                removed = cursor.rowcount or 0
        return len(stale) + int(removed)

    def _confirm_cached_session(self, context: SessionContext) -> SessionContext | None:
        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    """
                    SELECT remember_me, expires_at
                    FROM app_sessions
                    WHERE token_hash = %s
                    """,
                    (context.token_hash,),
                )
                row = cursor.fetchone()
        if not row or row["expires_at"] < datetime.utcnow():
            return None
        context.remember_me = bool(row["remember_me"])
        context.expires_at = row["expires_at"]
        return context

    def token_hashes_for_user(self, user_id: int) -> list[str]:
        now = datetime.utcnow()
        with self._lock:
            found = {
                token_hash
                for token_hash, context in self._memory_sessions.items()
                if context.user_id == user_id and context.expires_at >= now
            }
        try:
            with get_db() as conn:
                with conn.cursor() as cursor:
                    cursor.execute(
                        """
                        SELECT s.token_hash
                        FROM app_sessions s
                        JOIN ews_accounts a ON a.id = s.ews_account_id
                        JOIN users u ON u.email = a.email
                        WHERE u.id = %s AND s.expires_at >= %s
                        """,
                        (user_id, now),
                    )
                    rows = cursor.fetchall()
        except Exception:
            logger.debug("Session lookup for notifications failed", exc_info=True)
            rows = []
        for row in rows:
            token_hash = row.get("token_hash")
            if token_hash:
                found.add(token_hash)
        return list(found)

    def get_session(self, token: str) -> SessionContext | None:
        token_hash = crypto_service.hash_token(token)
        return self.get_session_by_hash(token_hash)

    def get_session_by_hash(self, token_hash: str) -> SessionContext | None:
        now_mono = time.monotonic()
        with self._lock:
            context = self._memory_sessions.get(token_hash)
            fresh_until = self._cache_fresh_until.get(token_hash, 0.0)

        if context is not None and now_mono < fresh_until:
            if context.expires_at < datetime.utcnow():
                self.delete_session(token_hash)
                return None
            return context

        if context is not None:
            confirmed = self._confirm_cached_session(context)
            if confirmed is None:
                self.delete_session(token_hash)
                return None
            self._remember(confirmed)
            return confirmed

        loaded = self._load_db_session(token_hash)
        if loaded is None:
            return None
        self._remember(loaded)
        return loaded

    def _account_lock_for(self, token_hash: str) -> Lock:
        with self._lock:
            lock = self._account_locks.get(token_hash)
            if lock is None:
                lock = Lock()
                self._account_locks[token_hash] = lock
            return lock

    def _drop_cached_account(self, token_hash: str) -> None:
        with self._lock:
            account = self._account_cache.pop(token_hash, None)
        ews_service.close_account(account)

    def get_account(self, context: SessionContext) -> Account:
        with self._lock:
            cached = self._account_cache.get(context.token_hash)
            if cached is not None:
                return cached

        account = ews_service.connect_account(
            context.username, context.password, context.email
        )

        with self._lock:
            self._account_cache[context.token_hash] = account

        return account

    def run_with_account(
        self,
        context: SessionContext,
        operation: Callable[[Account], T],
        *,
        lock_timeout: float = -1,
    ) -> T:
        """Execute exchangelib work under a per-session lock (not thread-safe)."""
        token_hash = context.token_hash
        lock = self._account_lock_for(token_hash)
        with self._lock:
            waiting = self._account_waiters.get(token_hash, 0)
            if waiting >= max(1, settings.ews_max_queued_per_session):
                raise EwsConnectionError(
                    "Too many Exchange requests queued for this session"
                )
            self._account_waiters[token_hash] = waiting + 1
        try:
            acquired = lock.acquire(timeout=lock_timeout)
        finally:
            with self._lock:
                remaining = self._account_waiters.get(token_hash, 1) - 1
                if remaining > 0:
                    self._account_waiters[token_hash] = remaining
                else:
                    self._account_waiters.pop(token_hash, None)
        if not acquired:
            raise EwsConnectionError(
                "Previous Exchange request for this session is still running"
            )
        try:
            account = self.get_account(context)
            try:
                return operation(account)
            except (EwsConnectionError, TransportError, ErrorTimeoutExpired) as exc:
                # Throttling is not a broken connection: reconnecting would
                # only add verification requests to an exhausted budget.
                if server_busy_cause(exc) is None:
                    self._drop_cached_account(token_hash)
                raise
        finally:
            lock.release()

    def refresh_exchange_connection(self, context: SessionContext) -> SessionContext:
        """Re-login to Exchange/OWA with stored credentials and keep the app token."""
        from app.services.owa_transport import owa_transport

        account = ews_service.connect_account(
            context.username, context.password, context.email
        )
        self._drop_cached_account(context.token_hash)
        context.ews_refreshed_at = datetime.utcnow()
        self._remember(context)
        with self._lock:
            self._account_cache[context.token_hash] = account
        owa_transport.refresh_login(context)
        return context

    def refresh_live_exchange_sessions(self) -> None:
        interval = timedelta(hours=max(1, settings.ews_refresh_interval_hours))
        now = datetime.utcnow()
        from app.services.owa_transport import owa_transport

        with self._lock:
            contexts = list(self._memory_sessions.values())
            cached_accounts = set(self._account_cache)

        live = [
            context
            for context in contexts
            if context.token_hash in cached_accounts
            or owa_transport.has_session(context.token_hash)
        ]

        for context in live:
            last = context.ews_refreshed_at or now
            if now - last < interval:
                continue
            try:
                self.refresh_exchange_connection(context)
            except Exception:
                logger.warning(
                    "Silent EWS refresh failed for %s",
                    context.email,
                    exc_info=True,
                )

    def refresh_user_profile(self, context: SessionContext) -> UserProfile:
        account = self.get_account(context)
        user = self._sync_user_profile(
            account, context.ews_account_id or 0, context.username
        )
        context.user = user
        context.user_id = user.id
        self._remember(context)
        return user

    def _forget_local_session(self, token_hash: str) -> None:
        from app.services.ews_notification_service import ews_notification_service
        from app.services.owa_transport import owa_transport

        ews_notification_service.stop_for_session(token_hash)
        owa_transport.drop_session(token_hash)
        with self._lock:
            self._memory_sessions.pop(token_hash, None)
            self._cache_fresh_until.pop(token_hash, None)
            account = self._account_cache.pop(token_hash, None)
            self._account_locks.pop(token_hash, None)
            self._account_waiters.pop(token_hash, None)
        ews_service.close_account(account)

    def delete_session(self, token_hash: str) -> None:
        self._forget_local_session(token_hash)

        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    "DELETE FROM app_sessions WHERE token_hash = %s",
                    (token_hash,),
                )

    def logout(self, token: str) -> None:
        token_hash = crypto_service.hash_token(token)
        self.delete_session(token_hash)

    def remember_device_if_missing(
        self,
        token_hash: str,
        device_name: str | None,
        os_name: str | None,
        ip_country: str | None,
    ) -> None:
        """Fill a missing device name and OS. Refresh the IP location when it is known."""
        if not any((device_name, os_name, ip_country)):
            return
        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    """
                    UPDATE app_sessions
                    SET device_name = COALESCE(device_name, %s),
                        os_name = COALESCE(os_name, %s),
                        ip_country = COALESCE(%s, ip_country)
                    WHERE token_hash = %s
                    """,
                    (device_name, os_name, ip_country, token_hash),
                )

    def list_account_sessions(
        self, ews_account_id: int, current_token_hash: str
    ) -> list[SessionDevice]:
        now = datetime.utcnow()
        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    """
                    SELECT id, token_hash, device_name, os_name, ip_country, created_at
                    FROM app_sessions
                    WHERE ews_account_id = %s AND expires_at >= %s
                    ORDER BY created_at DESC, id DESC
                    """,
                    (ews_account_id, now),
                )
                rows = cursor.fetchall()

        devices = [
            SessionDevice(
                id=row["id"],
                device_name=row.get("device_name"),
                os_name=row.get("os_name"),
                ip_country=row.get("ip_country"),
                logged_in_at=row["created_at"],
                is_current=row["token_hash"] == current_token_hash,
            )
            for row in rows
        ]
        current = [item for item in devices if item.is_current]
        others = [item for item in devices if not item.is_current]
        return current + others

    def delete_account_session(self, session_id: int, ews_account_id: int) -> bool:
        with get_db() as conn:
            with conn.cursor() as cursor:
                cursor.execute(
                    """
                    SELECT token_hash
                    FROM app_sessions
                    WHERE id = %s AND ews_account_id = %s
                    """,
                    (session_id, ews_account_id),
                )
                row = cursor.fetchone()
        if not row:
            return False
        self.delete_session(row["token_hash"])
        return True


def session_user_dict(context: SessionContext) -> dict:
    return user_profile_to_dict(context.user)


session_service = SessionService()
