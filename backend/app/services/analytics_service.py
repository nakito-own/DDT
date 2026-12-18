import logging
from dataclasses import dataclass
from datetime import datetime, timezone
from threading import Lock
from time import monotonic

from app.config import settings
from app.services.analytics_processor import build_dataset
from app.services.analytics_queries import AnalyticsFilterSpec, query_dashboard
from app.services.itsm_export import (
    ORG_MAP_SHEET,
    UNMAPPED_OIV,
    build_itsm_dataset,
    parse_org_map,
    sheet_is_itsm_export,
)
from app.services.dashboard_cache import (
    dashboard_slot,
    filter_cache_key,
    sheets_dashboard_cache,
)
from app.services.google_sheets_client import (
    GoogleSheetsAccessError,
    GoogleSheetsConfigError,
    google_sheets_client,
)

logger = logging.getLogger(__name__)


class AnalyticsNotConfiguredError(RuntimeError):
    pass


@dataclass(frozen=True)
class _CachedDataset:
    payload: dict
    expires_at: float


class AnalyticsService:
    def __init__(self, source: str = "stp") -> None:
        self.source = source
        self._lock = Lock()
        self._fetch_lock = Lock()
        self._cache: _CachedDataset | None = None

    def query(
        self,
        spec: AnalyticsFilterSpec,
        *,
        table_limit: int,
        table_offset: int,
        refresh: bool = False,
        allow_stale: bool = False,
    ) -> dict:
        dataset = self._load(refresh=refresh, allow_stale=allow_stale)
        fetched_at = dataset["fetched_at"]
        key = filter_cache_key(
            self.source,
            spec,
            fetched_at=fetched_at,
            table_limit=table_limit,
            table_offset=table_offset,
        )

        def build() -> dict:
            with dashboard_slot():
                return query_dashboard(
                    dataset,
                    spec,
                    table_limit=table_limit,
                    table_offset=table_offset,
                )

        aggregated = sheets_dashboard_cache.compute_once(key, build)
        return {
            "spreadsheet_id": dataset["spreadsheet_id"],
            "sheet_name": dataset["sheet_name"],
            "fetched_at": fetched_at,
            "itsm_base_url": settings.analytics_itsm_base_url,
            **aggregated,
        }

    def get_applications(self, *, refresh: bool = False) -> dict:
        dataset = self._load(refresh=refresh, allow_stale=False)
        return {
            "spreadsheet_id": dataset["spreadsheet_id"],
            "sheet_name": dataset["sheet_name"],
            "fetched_at": dataset["fetched_at"],
            "total": len(dataset["tickets"]),
            "applications": dataset["tickets"],
        }

    def _load(self, *, refresh: bool, allow_stale: bool) -> dict:
        if not refresh:
            cached = self._read_cache(allow_stale=allow_stale)
            if cached is not None:
                return cached

        with self._fetch_lock:
            if not refresh:
                cached = self._read_cache(allow_stale=allow_stale)
                if cached is not None:
                    return cached
            try:
                payload = self._fetch_and_parse()
            except GoogleSheetsAccessError as exc:
                stale = self._read_cache(allow_stale=True)
                if stale is None or exc.status_code not in {502, 504}:
                    raise
                logger.warning(
                    "Google Sheets fetch failed; serving cached analytics from %s",
                    stale.get("fetched_at"),
                )
                return stale
            except TimeoutError:
                stale = self._read_cache(allow_stale=True)
                if stale is None:
                    raise
                logger.warning(
                    "Google Sheets fetch timed out; serving cached analytics from %s",
                    stale.get("fetched_at"),
                )
                return stale
            self._write_cache(payload)
            return payload

    def _fetch_and_parse(self) -> dict:
        if self.source == "stp_itsm":
            return self._fetch_itsm()
        return self._fetch_stp()

    def _fetch_stp(self) -> dict:
        spreadsheet_id = settings.google_sheets_spreadsheet_id.strip()
        sheet_name = settings.google_sheets_sheet_name.strip()
        if not spreadsheet_id or not sheet_name:
            raise AnalyticsNotConfiguredError(
                "GOOGLE_SHEETS_SPREADSHEET_ID and GOOGLE_SHEETS_SHEET_NAME are required"
            )

        try:
            values = google_sheets_client.fetch_sheet_values(
                spreadsheet_id, sheet_name
            )
        except GoogleSheetsConfigError as exc:
            raise AnalyticsNotConfiguredError(str(exc)) from exc

        return {
            "spreadsheet_id": spreadsheet_id,
            "sheet_name": sheet_name,
            "fetched_at": datetime.now(timezone.utc),
            **build_dataset(values),
        }

    def _fetch_itsm(self) -> dict:
        spreadsheet_id = settings.google_sheets_itsm_spreadsheet_id.strip()
        if not spreadsheet_id:
            raise AnalyticsNotConfiguredError(
                "GOOGLE_SHEETS_ITSM_SPREADSHEET_ID is required"
            )

        try:
            titles = google_sheets_client.list_sheet_titles(spreadsheet_id)
            tables: list[list[list[object]]] = []
            used: list[str] = []
            org_map: dict[str, str] = {}
            for title in titles:
                if title.strip().casefold() == ORG_MAP_SHEET:
                    org_map = parse_org_map(
                        google_sheets_client.fetch_sheet_values(spreadsheet_id, title)
                    )
                    continue
                values = google_sheets_client.fetch_sheet_values(spreadsheet_id, title)
                if not sheet_is_itsm_export(values):
                    continue
                tables.append(values)
                used.append(title)
        except GoogleSheetsConfigError as exc:
            raise AnalyticsNotConfiguredError(str(exc)) from exc
        if not tables:
            raise AnalyticsNotConfiguredError(
                "В таблице export ITSM нет листов с выгрузкой заявок"
            )
        if not org_map:
            logger.warning(
                "Лист %s пуст или не найден: ОИВ будет «%s»",
                ORG_MAP_SHEET,
                UNMAPPED_OIV,
            )

        return {
            "spreadsheet_id": spreadsheet_id,
            "sheet_name": ", ".join(used),
            "fetched_at": datetime.now(timezone.utc),
            **build_itsm_dataset(tables, org_map),
        }

    def _read_cache(self, *, allow_stale: bool) -> dict | None:
        with self._lock:
            if self._cache is None:
                return None
            if not allow_stale and monotonic() >= self._cache.expires_at:
                return None
            return self._cache.payload

    def _write_cache(self, payload: dict) -> None:
        ttl = max(settings.google_sheets_cache_ttl_seconds, 0)
        with self._lock:
            self._cache = _CachedDataset(
                payload=payload,
                expires_at=monotonic() + ttl,
            )


analytics_service = AnalyticsService()
itsm_analytics_service = AnalyticsService(source="stp_itsm")


def analytics_service_for(source: str) -> AnalyticsService:
    if source == "stp_itsm":
        return itsm_analytics_service
    return analytics_service
