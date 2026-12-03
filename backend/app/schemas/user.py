from datetime import datetime

from pydantic import (
    BaseModel,
    ConfigDict,
    EmailStr,
    Field,
    field_validator,
    model_validator,
)


class UserCreate(BaseModel):
    """Data required to register a new user."""

    full_name: str = Field(min_length=2, max_length=80)
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)
    confirm_password: str = Field(min_length=8, max_length=128)

    @model_validator(mode="after")
    def validate_passwords(self):
        if self.password != self.confirm_password:
            raise ValueError("Passwords do not match")
        return self


class UserLogin(BaseModel):
    """Credentials submitted during login."""

    email: EmailStr
    password: str = Field(min_length=8, max_length=128)


class UserResponse(BaseModel):
    """Public user information returned by the API."""

    id: str
    email: EmailStr
    full_name: str
    is_active: bool
    created_at: datetime


class TokenResponse(BaseModel):
    """Authentication tokens returned after login."""

    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_in: int


class RefreshTokenRequest(BaseModel):
    """Refresh token submitted to renew an access token."""

    refresh_token: str


class UserProfileUpdate(BaseModel):
    """Payload for updating the authenticated user's display name."""

    model_config = ConfigDict(extra="forbid")

    name: str = Field(min_length=1, max_length=100)

    @field_validator("name")
    @classmethod
    def strip_and_validate_name(cls, value: str) -> str:
        """Trim whitespace and reject blank names."""
        trimmed = value.strip()
        if not trimmed:
            raise ValueError("Name is required.")
        if len(trimmed) > 100:
            raise ValueError("Name must not exceed 100 characters.")
        return trimmed


class UserProfileResponse(BaseModel):
    """User profile payload matching the Flutter UserProfile model."""

    model_config = ConfigDict(populate_by_name=True)

    userId: str
    name: str
    email: EmailStr
    createdAt: datetime
