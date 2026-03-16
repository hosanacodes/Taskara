from pydantic import BaseModel
from datetime import datetime
from typing import Optional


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


class SubtaskResponse(SubtaskBase):
    id: str
    task_id: str
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True