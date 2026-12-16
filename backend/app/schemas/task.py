from pydantic import BaseModel, BeforeValidator
from datetime import datetime
from typing import Annotated, Optional, List
from app.schemas.subtask import SubtaskResponse
from app.schemas.tag import TagResponse
from app.schemas.recurrence import RecurrenceRuleResponse

# The earliest a reminder can be set before a task's due_at: one week.
REMINDER_MINS_MAX = 10080

TASK_KINDS = ("task", "event")


def reminder_mins_or_none(value) -> Optional[int]:
    """
    value when it is a whole number of minutes from 1 to REMINDER_MINS_MAX,
    otherwise None, which means no reminder.
    """
    # type() rather than isinstance(): true and false are not minutes.
    if type(value) is int and 1 <= value <= REMINDER_MINS_MAX:
        return value
    return None


# Minutes before due_at at which to remind. An invalid value is not an error:
# it becomes None.
ReminderMins = Annotated[Optional[int], BeforeValidator(reminder_mins_or_none)]


class TaskBase(BaseModel):
    title: str
    description: Optional[str] = None
    status: str = "pending"             # 'pending' | 'ongoing' | 'done'
    priority: str = "medium"            # 'low' | 'medium' | 'high' | 'urgent'
    kind: str = "task"                  # 'task' | 'event'
    start_at: Optional[datetime] = None
    due_at: Optional[datetime] = None
    end_at: Optional[datetime] = None
    is_all_day: bool = False
    location: Optional[str] = None
    duration_mins: Optional[int] = None
    reminder_mins: ReminderMins = None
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
    kind: Optional[str] = None
    start_at: Optional[datetime] = None
    due_at: Optional[datetime] = None
    end_at: Optional[datetime] = None
    is_all_day: Optional[bool] = None
    location: Optional[str] = None
    duration_mins: Optional[int] = None
    reminder_mins: ReminderMins = None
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