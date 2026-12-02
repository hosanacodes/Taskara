import uuid
from sqlalchemy import Column, String, Integer, DateTime, ARRAY, ForeignKey, func
from sqlalchemy.orm import relationship
from app.services.database import Base


class RecurrenceRule(Base):
    __tablename__ = "recurrence_rules"

    id            = Column(String, primary_key=True, default=lambda: str(uuid.uuid4()))
    user_id       = Column(String, ForeignKey("users.id"), nullable=False)
    frequency     = Column(String, nullable=False)          # 'daily' | 'weekly' | 'monthly'
    interval      = Column(Integer, nullable=False, default=1)
    days_of_week  = Column(ARRAY(String), nullable=True)    # e.g. ['mon', 'wed'] — weekly only
    day_of_month  = Column(Integer, nullable=True)          # e.g. 15 — monthly only
    week_of_month = Column(Integer, nullable=True)          # e.g. -1 for last — monthly only
    end_date      = Column(DateTime(timezone=True), nullable=True)
    max_count     = Column(Integer, nullable=True)
    created_at    = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)

    # Relationships: every task of the series shares this rule.
    tasks = relationship("Task", back_populates="recurrence")