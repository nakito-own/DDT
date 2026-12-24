import asyncio

from urllib.parse import quote

from fastapi import APIRouter, Depends, HTTPException, Query, status
from fastapi.responses import Response

from app.dependencies import get_current_session
from app.schemas.analytics import (
    AnalyticsApplicationsResponse,
    AnalyticsPresentationRequest,
    AnalyticsQueryRequest,
    AnalyticsQueryResponse,
)
from app.services.analytics_pptx import build_analytics_pptx
from app.services.analytics_queries import AnalyticsFilterSpec
from app.services.analytics_service import (
    AnalyticsNotConfiguredError,
    analytics_service_for,
)
from app.services.dashboard_cache import DashboardBusyError, DashboardTimeoutError
from app.services.google_sheets_client import GoogleSheetsAccessError
from app.services.session_service import SessionContext

router = APIRouter()


def _map_errors(exc: Exception) -> HTTPException:
    if isinstance(exc, AnalyticsNotConfiguredError):
        return HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc),
        )
    if isinstance(exc, GoogleSheetsAccessError):
        if exc.status_code == 404:
            status_code = status.HTTP_404_NOT_FOUND
        elif exc.status_code == 504:
            status_code = status.HTTP_504_GATEWAY_TIMEOUT
        else:
            status_code = status.HTTP_502_BAD_GATEWAY
        return HTTPException(status_code=status_code, detail=str(exc))
    if isinstance(exc, (TimeoutError, DashboardTimeoutError, DashboardBusyError)):
        return HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc) if str(exc) else "Сервис аналитики занят. Повторите запрос.",
        )
    raise exc


@router.post("/presentation")
async def export_presentation(
    body: AnalyticsPresentationRequest,
    _context: SessionContext = Depends(get_current_session),
):
    payload = build_analytics_pptx(body)
    filename = f"{body.title}.pptx"
    encoded = quote(filename)
    return Response(
        content=payload,
        media_type=(
            "application/vnd.openxmlformats-officedocument.presentationml.presentation"
        ),
        headers={
            "Content-Disposition": (
                f"attachment; filename=\"analytics.pptx\"; filename*=UTF-8''{encoded}"
            )
        },
    )


@router.post("/query", response_model=AnalyticsQueryResponse)
async def query_dashboard(
    body: AnalyticsQueryRequest,
    _context: SessionContext = Depends(get_current_session),
):
    spec = AnalyticsFilterSpec(
        date_column=body.date_column,
        period_start=body.period_start,
        period_end=body.period_end,
        selected=body.selected,
        queries=body.queries,
        exclude_weekends=body.exclude_weekends,
    )
    try:
        payload = await asyncio.to_thread(
            analytics_service_for(body.source).query,
            spec,
            table_limit=body.table_limit,
            table_offset=body.table_offset,
            refresh=body.refresh,
            allow_stale=body.allow_stale,
        )
    except (
        AnalyticsNotConfiguredError,
        GoogleSheetsAccessError,
        TimeoutError,
        DashboardBusyError,
        DashboardTimeoutError,
    ) as exc:
        raise _map_errors(exc) from exc
    return payload


@router.get("/applications", response_model=AnalyticsApplicationsResponse)
async def get_applications(
    refresh: bool = Query(default=False),
    source: str = Query(default="stp_itsm", pattern="^stp_itsm$"),
    _context: SessionContext = Depends(get_current_session),
):
    try:
        payload = await asyncio.to_thread(
            analytics_service_for(source).get_applications,
            refresh=refresh,
        )
    except (
        AnalyticsNotConfiguredError,
        GoogleSheetsAccessError,
        TimeoutError,
        DashboardBusyError,
        DashboardTimeoutError,
    ) as exc:
        raise _map_errors(exc) from exc
    return payload
