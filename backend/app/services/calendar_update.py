from datetime import datetime
from zoneinfo import ZoneInfo

from exchangelib import Attendee, CalendarItem, EWSDateTime, EWSTimeZone, Mailbox
from exchangelib.errors import ErrorItemNotFound
from exchangelib.queryset import DoesNotExist

from app.config import settings
from app.schemas.calendar import (
    CalendarAttendeeIn,
    CalendarEventDeleteRequest,
    CalendarEventDeleteResponse,
    CalendarEventUpdateRequest,
    CalendarEventUpdateResponse,
)


class CalendarUpdateError(Exception):
    pass


def update_calendar_event(
    account, payload: CalendarEventUpdateRequest
) -> CalendarEventUpdateResponse:
    if not payload.end > payload.start:
        raise CalendarUpdateError("Окончание должно быть позже начала")

    tz = EWSTimeZone.from_timezone(ZoneInfo(settings.ews_timezone))
    try:
        item = account.calendar.get(id=payload.event_id)
    except (DoesNotExist, ErrorItemNotFound) as exc:
        raise CalendarUpdateError("Событие не найдено") from exc
    if not isinstance(item, CalendarItem):
        raise CalendarUpdateError("Событие не найдено")

    try:
        item.subject = payload.subject.strip()
        item.start = _as_ews(payload.start, tz)
        item.end = _as_ews(payload.end, tz)
        item.location = payload.location.strip() or None
        fields = ["subject", "start", "end", "location"]

        if payload.sync_details or payload.body.strip():
            item.body = payload.body
            fields.append("body")
        if payload.sync_details:
            item.required_attendees = _attendees(payload.attendees)
            item.optional_attendees = _attendees(payload.optional_attendees)
            fields.extend(["required_attendees", "optional_attendees"])

        meeting = (
            payload.is_meeting
            or bool(getattr(item, "is_meeting", False))
            or bool(item.required_attendees)
            or bool(item.optional_attendees)
        )
        item.save(
            update_fields=fields,
            conflict_resolution="AlwaysOverwrite",
            send_meeting_invitations=(
                "SendToAllAndSaveCopy" if meeting else "SendToNone"
            ),
        )
    except CalendarUpdateError:
        raise
    except Exception as exc:
        raise CalendarUpdateError(
            str(exc).strip() or "Не удалось сохранить событие"
        ) from exc

    location = item.location
    if location is not None and not isinstance(location, str):
        location = getattr(location, "display_name", None) or str(location)
    return CalendarEventUpdateResponse(
        id=item.id or payload.event_id,
        subject=item.subject or payload.subject,
        start=_plain_datetime(item.start),
        end=_plain_datetime(item.end),
        location=location or None,
        is_meeting=bool(getattr(item, "is_meeting", meeting)),
    )


def delete_calendar_event(
    account, payload: CalendarEventDeleteRequest
) -> CalendarEventDeleteResponse:
    try:
        item = account.calendar.get(id=payload.event_id)
    except (DoesNotExist, ErrorItemNotFound) as exc:
        raise CalendarUpdateError("Событие не найдено") from exc
    if not isinstance(item, CalendarItem):
        raise CalendarUpdateError("Событие не найдено")
    if not _authored_by_account(account, item):
        raise CalendarUpdateError("Удалить событие может только организатор")

    meeting = bool(getattr(item, "is_meeting", False)) or bool(
        item.required_attendees
    ) or bool(item.optional_attendees)
    try:
        item.move_to_trash(
            send_meeting_cancellations=(
                "SendToAllAndSaveCopy" if meeting else "SendToNone"
            )
        )
    except Exception as exc:
        raise CalendarUpdateError(
            str(exc).strip() or "Не удалось удалить событие"
        ) from exc
    return CalendarEventDeleteResponse(id=payload.event_id)


def _authored_by_account(account, item: CalendarItem) -> bool:
    organizer = getattr(item, "organizer", None)
    email = (getattr(organizer, "email_address", None) or "").strip().lower()
    own = str(getattr(account, "primary_smtp_address", "") or "").strip().lower()
    if email and own and email == own:
        return True
    if not email and not getattr(item, "is_meeting", False):
        return True
    return False


def _attendees(people: list[CalendarAttendeeIn]) -> list[Attendee]:
    result = []
    for person in people:
        email = person.email.strip()
        if not email:
            continue
        name = person.display_name.strip() or email
        result.append(Attendee(mailbox=Mailbox(email_address=email, name=name)))
    return result


def _as_ews(value: datetime, tz: EWSTimeZone) -> EWSDateTime:
    zone = ZoneInfo(settings.ews_timezone)
    local = value.astimezone(zone) if value.tzinfo else value.replace(tzinfo=zone)
    # from_datetime принимает только datetime.datetime, не EWSDateTime.
    plain = datetime(
        local.year,
        local.month,
        local.day,
        local.hour,
        local.minute,
        local.second,
        local.microsecond,
    )
    return EWSDateTime(
        plain.year,
        plain.month,
        plain.day,
        plain.hour,
        plain.minute,
        plain.second,
        plain.microsecond,
        tzinfo=tz,
    )


def _plain_datetime(value) -> datetime | None:
    if value is None:
        return None
    if isinstance(value, datetime):
        return datetime(
            value.year,
            value.month,
            value.day,
            value.hour,
            value.minute,
            value.second,
            value.microsecond,
        )
    return None
