from pydantic import BaseModel, ConfigDict, Field, field_validator
from datetime import datetime
from typing import Optional

TITLE_MAX_LENGTH = 500


class SubtaskBase(BaseModel):
    title: str
    is_done: bool = False
    position: int = 0


class SubtaskCreate(SubtaskBase):
    pass


class SubtaskUpdate(BaseModel):
    title: Optional[str] = None
    is_done: Optional[bool] = None
    position: Optional[int] = None


class SubtaskSyncIn(BaseModel):
    """A sub-task as the app sends it in a sync change. Unknown keys are
    ignored. The id, when sent, must be the change's entity_id."""

    model_config = ConfigDict(extra="ignore")

    id: Optional[str] = None
    task_id: str = Field(min_length=1)
    title: str
    is_done: bool = False
    position: int = Field(0, ge=0)
    created_at: Optional[datetime] = None
    updated_at: Optional[datetime] = None

    @field_validator("title")
    @classmethod
    def _trim_title(cls, value: str) -> str:
        # Stored trimmed: 1 to TITLE_MAX_LENGTH characters.
        value = value.strip()
        if not 1 <= len(value) <= TITLE_MAX_LENGTH:
            raise ValueError(f"must be 1 to {TITLE_MAX_LENGTH} characters")
        return value


class SubtaskResponse(SubtaskBase):
    id: str
    task_id: str
    created_at: datetime
    updated_at: datetime
    deleted_at: Optional[datetime] = None

    class Config:
        from_attributes = True
