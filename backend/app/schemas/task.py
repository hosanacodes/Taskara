from pydantic import BaseModel
from datetime import datetime
from typing import Optional, List
from app.schemas.subtask import SubtaskResponse
from app.schemas.tag import TagResponse
from app.schemas.recurrence import RecurrenceRuleResponse


class TaskBase(BaseModel):
    title: str
    description: Optional[str] = None
    status: str = "pending"             # 'pending' | 'ongoing' | 'done'
    priority: str = "medium"            # 'low' | 'medium' | 'high' | 'urgent'
    start_at: Optional[datetime] = None
    due_at: Optional[datetime] = None
    duration_mins: Optional[int] = None
    category_id: Optional[str] = None
    is_recurring: bool = False


class TaskCreate(TaskBase):
    tags: Optional[List[str]] = []      # list of tag names
    recurrence: Optional[dict] = None   # recurrence rule data if recurring


class TaskUpdate(BaseModel):
    title: Optional[str] = None
    description: Optional[str] = None
    status: Optional[str] = None
    priority: Optional[str] = None
    start_at: Optional[datetime] = None
    due_at: Optional[datetime] = None
    duration_mins: Optional[int] = None
    category_id: Optional[str] = None
    is_recurring: Optional[bool] = None
    tags: Optional[List[str]] = None
    recurrence: Optional[dict] = None


class TaskResponse(TaskBase):
    id: str
    user_id: str
    recurrence_id: Optional[str] = None
    completed_at: Optional[datetime] = None
    created_at: datetime
    updated_at: datetime
    deleted_at: Optional[datetime] = None
    subtasks: List[SubtaskResponse] = []
    tags: List[TagResponse] = []
    recurrence: Optional[RecurrenceRuleResponse] = None

    class Config:
        from_attributes = True