from pydantic import BaseModel, ConfigDict, Field
from datetime import datetime
from typing import Literal, Optional, List

Frequency = Literal["daily", "weekly", "monthly"]
Weekday = Literal["mon", "tue", "wed", "thu", "fri", "sat", "sun"]


class RecurrenceRuleBase(BaseModel):
    frequency: str                        # 'daily' | 'weekly' | 'monthly'
    interval: int = 1                     # every N frequency units
    days_of_week: Optional[List[str]] = None   # e.g. ["mon", "wed"] — weekly only
    day_of_month: Optional[int] = None         # e.g. 15 — monthly only
    week_of_month: Optional[int] = None        # e.g. -1 for last — monthly only
    end_date: Optional[datetime] = None        # stop recurring after this date
    max_count: Optional[int] = None            # stop after N occurrences


class RecurrenceRuleCreate(RecurrenceRuleBase):
    pass


class RecurrenceRuleUpdate(BaseModel):
    frequency: Optional[str] = None
    interval: Optional[int] = None
    days_of_week: Optional[List[str]] = None
    day_of_month: Optional[int] = None
    week_of_month: Optional[int] = None
    end_date: Optional[datetime] = None
    max_count: Optional[int] = None


class RecurrenceRuleSyncIn(BaseModel):
    """A rule as the app sends it in a sync change. Unknown keys (id, user_id)
    are ignored: the id comes from the change and the owner is the caller."""

    model_config = ConfigDict(extra="ignore")

    frequency: Frequency
    interval: int = Field(1, ge=1)
    days_of_week: Optional[List[Weekday]] = None
    day_of_month: Optional[int] = Field(None, ge=1, le=31)
    week_of_month: Optional[int] = Field(None, ge=-1, le=5)
    end_date: Optional[datetime] = None
    max_count: Optional[int] = Field(None, ge=1)
    created_at: Optional[datetime] = None


class RecurrenceRuleResponse(RecurrenceRuleBase):
    id: str
    user_id: str
    created_at: datetime

    class Config:
        from_attributes = True
