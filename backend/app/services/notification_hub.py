import asyncio
import json
import logging
import threading
import time
from dataclasses import dataclass, field

from fastapi import WebSocket

logger = logging.getLogger(__name__)

_PENDING_LIMIT = 50
_PENDING_TTL_SECONDS = 15 * 60


@dataclass
class _SessionConnections:
    websockets: set[WebSocket] = field(default_factory=set)


class NotificationHub:
    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._sessions: dict[str, _SessionConnections] = {}
        self._pending: dict[str, list[tuple[float, dict]]] = {}
        self._loop: asyncio.AbstractEventLoop | None = None

    def set_loop(self, loop: asyncio.AbstractEventLoop) -> None:
        self._loop = loop

    async def connect(self, token_hash: str, websocket: WebSocket) -> None:
        await websocket.accept()
        with self._lock:
            bucket = self._sessions.setdefault(token_hash, _SessionConnections())
            bucket.websockets.add(websocket)
        self.flush(token_hash)

    async def disconnect(self, token_hash: str, websocket: WebSocket) -> None:
        with self._lock:
            bucket = self._sessions.get(token_hash)
            if bucket is None:
                return
            bucket.websockets.discard(websocket)
            if not bucket.websockets:
                self._sessions.pop(token_hash, None)

    def has_connections(self, token_hash: str) -> bool:
        with self._lock:
            bucket = self._sessions.get(token_hash)
            return bool(bucket and bucket.websockets)

    def publish_threadsafe(self, token_hash: str, payload: dict) -> bool:
        """Доставить сейчас или подержать до ближайшего сокета.

        Короткий обрыв websocket больше не выбрасывает назначение, письмо
        или приглашение: клиент получит их сразу после переподключения.
        """
        now = time.monotonic()
        with self._lock:
            self._purge_pending_locked(now)
            bucket = self._sessions.get(token_hash)
            online = bool(bucket and bucket.websockets)
            if not online:
                if _is_silent(payload):
                    return False
                queued = self._pending.setdefault(token_hash, [])
                queued.append((now, payload))
                del queued[:-_PENDING_LIMIT]
                return True
            queued = self._pending.pop(token_hash, [])

        for created, item in queued:
            if now - created > _PENDING_TTL_SECONDS:
                continue
            self.broadcast_json_threadsafe(token_hash, item)
        self.broadcast_json_threadsafe(token_hash, payload)
        return True

    def flush(self, token_hash: str) -> None:
        now = time.monotonic()
        with self._lock:
            self._purge_pending_locked(now)
            queued = self._pending.pop(token_hash, [])
        for created, item in queued:
            if now - created > _PENDING_TTL_SECONDS:
                continue
            self.broadcast_json_threadsafe(token_hash, item)

    def _purge_pending_locked(self, now: float) -> None:
        expired = [
            token_hash
            for token_hash, queued in self._pending.items()
            if queued and now - queued[-1][0] > _PENDING_TTL_SECONDS
        ]
        for token_hash in expired:
            self._pending.pop(token_hash, None)

    async def broadcast_json(self, token_hash: str, payload: dict) -> None:
        message = json.dumps(payload, default=str)
        with self._lock:
            bucket = self._sessions.get(token_hash)
            if bucket is None:
                return
            targets = list(bucket.websockets)

        stale: list[WebSocket] = []
        for websocket in targets:
            try:
                await websocket.send_text(message)
            except Exception:
                logger.debug("Removing stale notification websocket", exc_info=True)
                stale.append(websocket)

        if stale:
            with self._lock:
                bucket = self._sessions.get(token_hash)
                if bucket is None:
                    return
                for websocket in stale:
                    bucket.websockets.discard(websocket)
                if not bucket.websockets:
                    self._sessions.pop(token_hash, None)

    def broadcast_json_threadsafe(self, token_hash: str, payload: dict) -> None:
        if self._loop is None:
            logger.warning("Notification hub loop is not initialized")
            return
        asyncio.run_coroutine_threadsafe(
            self.broadcast_json(token_hash, payload),
            self._loop,
        )


def _is_silent(payload: dict) -> bool:
    data = payload.get("data")
    return isinstance(data, dict) and bool(data.get("silent"))


notification_hub = NotificationHub()
