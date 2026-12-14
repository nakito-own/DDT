from datetime import datetime

from pydantic import BaseModel, Field


class CalendarAttendeeIn(BaseModel):
    email: str
    display_name: str = ""


class CalendarEventUpdateRequest(BaseModel):
    event_id: str = Field(min_length=1)
    subject: str = Field(min_length=1, max_length=512)
    start: datetime
    end: datetime
    location: str = ""
    body: str = ""
    attendees: list[CalendarAttendeeIn] = []
    optional_attendees: list[CalendarAttendeeIn] = []
    is_meeting: bool = False
    sync_details: bool = False


class CalendarEventDeleteRequest(BaseModel):
    event_id: str = Field(min_length=1)


class CalendarEventDeleteResponse(BaseModel):
    id: str


class CalendarEventUpdateResponse(BaseModel):
    id: str
    subject: str
    start: datetime | None = None
    end: datetime | None = None
    location: str | None = None
    is_meeting: bool = False
