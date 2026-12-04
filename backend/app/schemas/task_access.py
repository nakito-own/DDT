from pydantic import BaseModel, Field


class TaskAccessUser(BaseModel):
    id: int
    name: str
    email: str
    display_name: str | None = None
    avatar_version: int | None = None


class TaskAccessSettingsResponse(BaseModel):
    invite_token: str
    grants: list[TaskAccessUser] = Field(default_factory=list)


class GrantTaskAccessRequest(BaseModel):
    user_id: int


class AcceptTaskInviteRequest(BaseModel):
    token: str = Field(min_length=8, max_length=64)


class SharedTaskQueueResponse(BaseModel):
    owner_id: int
    name: str
    email: str
    display_name: str | None = None
    avatar_version: int | None = None
