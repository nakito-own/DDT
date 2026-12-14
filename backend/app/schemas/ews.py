from datetime import datetime

from pydantic import BaseModel, EmailStr, Field


class UserProfileResponse(BaseModel):
    id: int
    name: str
    email: EmailStr
    username: str | None = None
    display_name: str | None = None
    job_title: str | None = None
    department: str | None = None
    phone: str | None = None
    office_location: str | None = None
    avatar_version: int | None = None


class LoginRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=1)
    username: str | None = None
    remember_me: bool = True
    device_name: str | None = Field(default=None, max_length=255)
    os_name: str | None = Field(default=None, max_length=128)
    # client_owa — пароль уже проверен расширением в браузере; VPS не ходит в EWS.
    auth_mode: str | None = Field(default=None, max_length=32)


class SessionDeviceRequest(BaseModel):
    device_name: str | None = Field(default=None, max_length=255)
    os_name: str | None = Field(default=None, max_length=128)


class SessionDeviceResponse(BaseModel):
    id: int
    device_name: str | None = None
    os_name: str | None = None
    ip_country: str | None = None
    logged_in_at: datetime
    is_current: bool


class SessionDeviceListResponse(BaseModel):
    sessions: list[SessionDeviceResponse]


class LoginResponse(BaseModel):
    session_token: str
    email: EmailStr
    expires_at: datetime
    user: UserProfileResponse


class MeResponse(BaseModel):
    email: EmailStr
    connected: bool
    remember_me: bool
    expires_at: datetime
    user: UserProfileResponse
