from pydantic import BaseModel, Field
from datetime import datetime
from typing import Optional

ICON_MAX_LENGTH = 32


class CategoryBase(BaseModel):
    name: str
    colour: str                         # hex colour string e.g. '#FF6B6B'


class CategoryCreate(CategoryBase):
    # Free text: the server does not check it against a list.
    icon: Optional[str] = Field(default=None, max_length=ICON_MAX_LENGTH)


class CategoryUpdate(BaseModel):
    name: Optional[str] = None
    colour: Optional[str] = None
    # Sent as null, it clears the icon; left out, the icon is kept.
    icon: Optional[str] = Field(default=None, max_length=ICON_MAX_LENGTH)


class CategoryResponse(CategoryBase):
    id: str
    user_id: str
    icon: Optional[str] = None
    created_at: datetime
    updated_at: datetime
    deleted_at: Optional[datetime] = None

    class Config:
        from_attributes = True
