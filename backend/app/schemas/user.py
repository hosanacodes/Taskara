from pydantic import BaseModel, EmailStr, Field, field_validator
from datetime import datetime
from typing import Optional

NAME_MAX_LENGTH = 80


class UserBase(BaseModel):
    email: Optional[EmailStr] = None


class UserCreate(UserBase):
    password: Optional[str] = None      # Optional — not needed for Google OAuth


class UserRegister(UserCreate):
    """Register request: UserCreate plus an optional display name."""
    name: Optional[str] = Field(default=None, max_length=NAME_MAX_LENGTH)

    @field_validator("name", mode="before")
    @classmethod
    def _trim_name(cls, value):
        # Trim; a blank name is treated as not given.
        if isinstance(value, str):
            return value.strip() or None
        return value


class UserResponse(UserBase):
    id: str
    name: Optional[str] = None
    created_at: datetime

    class Config:
        from_attributes = True


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"


class AuthResponse(TokenResponse):
    """
    Tokens plus the user's display name (null when unknown). [restored] is true
    when this sign-in brought back an account that had been deleted.
    """
    name: Optional[str] = None
    restored: bool = False
