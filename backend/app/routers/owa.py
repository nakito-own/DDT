from fastapi import APIRouter, Depends, HTTPException, Query, Request, status
from fastapi.responses import Response

from app.dependencies import get_current_session
from app.schemas.calendar import (
    CalendarEventDeleteRequest,
    CalendarEventDeleteResponse,
    CalendarEventUpdateRequest,
    CalendarEventUpdateResponse,
)
from app.services.calendar_update import (
    CalendarUpdateError,
    delete_calendar_event,
    update_calendar_event,
)
from app.services.ews_runtime import EwsOverloadedError, run_blocking, run_ews
from app.services.ews_service import EwsBusyError, EwsConnectionError
from app.services.owa_transport import OwaTransportError, owa_transport
from app.services.session_service import SessionContext

router = APIRouter()

# A 25 MB file is about 34 MB once base64-encoded inside the OWA JSON.
_MAX_BODY_BYTES = 40 * 1024 * 1024


@router.post("/service")
async def forward_owa_service(
    request: Request,
    action: str = Query(min_length=1, max_length=64),
    context: SessionContext = Depends(get_current_session),
):
    body = await request.body()
    if len(body) > _MAX_BODY_BYTES:
        raise HTTPException(
            status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
            detail="OWA request is too large",
        )
    try:
        status_code, content_type, payload = await run_blocking(
            owa_transport.forward_json,
            context,
            action,
            body,
        )
    except OwaTransportError as exc:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail=str(exc),
        ) from exc
    except EwsOverloadedError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc),
        ) from exc

    return Response(content=payload, status_code=status_code, media_type=content_type)


@router.post("/calendar/events/update", response_model=CalendarEventUpdateResponse)
async def update_calendar_item(
    payload: CalendarEventUpdateRequest,
    context: SessionContext = Depends(get_current_session),
):
    """Save a calendar item through EWS.

    OWA JSON UpdateItem accepts the call but drops
    SendMeetingInvitationsOrCancellations, so Exchange rejects every edit.
    """
    try:
        return await run_ews(context, update_calendar_event, payload)
    except CalendarUpdateError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc
    except EwsBusyError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc),
        ) from exc
    except EwsConnectionError as exc:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail=str(exc),
        ) from exc
    except EwsOverloadedError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc),
        ) from exc


@router.post("/calendar/events/delete", response_model=CalendarEventDeleteResponse)
async def delete_calendar_item(
    payload: CalendarEventDeleteRequest,
    context: SessionContext = Depends(get_current_session),
):
    """Delete a calendar item the current user organizes."""
    try:
        return await run_ews(context, delete_calendar_event, payload)
    except CalendarUpdateError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc
    except EwsBusyError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc),
        ) from exc
    except EwsConnectionError as exc:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail=str(exc),
        ) from exc
    except EwsOverloadedError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc),
        ) from exc
