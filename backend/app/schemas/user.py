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


class ProfileUpdate(BaseModel):
    """
    Body of PATCH /auth/me. The route checks the name, not this schema, so a bad
    one comes back as plain text. A missing key counts as empty.
    """
    name: str = ""


class PasswordChange(BaseModel):
    """
    Body of POST /auth/password. The route checks both passwords, not this
    schema, so a bad one comes back as plain text. A missing key counts as empty.
    """
    current_password: str = ""
    new_password: str = ""


class UserResponse(UserBase):
    """
    The caller's own user. [has_password] is false for an account that signs in
    with Google only.
    """
    id: str
    name: Optional[str] = None
    created_at: datetime
    has_password: bool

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
    [has_password] is false for an account that signs in with Google only.
    """
    name: Optional[str] = None
    restored: bool = False
    has_password: bool
