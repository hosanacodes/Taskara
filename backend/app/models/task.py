import uuid
from sqlalchemy import Column, String, Integer, Boolean, DateTime, ForeignKey, false, func
from sqlalchemy.orm import relationship
from app.services.database import Base
from app.models.tag import task_tags


class Task(Base):
    __tablename__ = "tasks"

    id            = Column(String, primary_key=True, default=lambda: str(uuid.uuid4()))
    user_id       = Column(String, ForeignKey("users.id"), nullable=False)
    title         = Column(String, nullable=False)
    description   = Column(String, nullable=True)
    status        = Column(String, nullable=False, default="pending")   # 'pending' | 'ongoing' | 'done'
    priority      = Column(String, nullable=False, default="medium")    # 'low' | 'medium' | 'high' | 'urgent'
    kind          = Column(String, nullable=False, default="task", server_default="task")  # 'task' | 'event'
    start_at      = Column(DateTime(timezone=True), nullable=True)
    due_at        = Column(DateTime(timezone=True), nullable=True)
    end_at        = Column(DateTime(timezone=True), nullable=True)
    is_all_day    = Column(Boolean, nullable=False, default=False, server_default=false())
    location      = Column(String, nullable=True)
    duration_mins = Column(Integer, nullable=True)
    # Minutes before due_at at which to remind; null means no reminder.
    reminder_mins = Column(Integer, nullable=True)
    category_id   = Column(String, ForeignKey("categories.id"), nullable=True)
    recurrence_id = Column(String, ForeignKey("recurrence_rules.id"), nullable=True)
    is_recurring  = Column(Boolean, nullable=False, default=False)
    completed_at  = Column(DateTime(timezone=True), nullable=True)
    created_at    = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at    = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)
    deleted_at    = Column(DateTime(timezone=True), nullable=True)      # soft delete
    # When the database last stored this row, by its own clock; the pull filters
    # on it. Nothing sets it by hand.
    server_updated_at = Column(
        DateTime(timezone=True),
        server_default=func.clock_timestamp(),
        onupdate=func.clock_timestamp(),
        nullable=False,
        index=True,
    )

    # Relationships
    user       = relationship("User", back_populates="tasks")
    category   = relationship("Category", back_populates="tasks")
    # Live sub-tasks only: soft-deleted ones never appear in this list.
    subtasks   = relationship(
        "Subtask",
        primaryjoin="and_(Subtask.task_id == Task.id, Subtask.deleted_at.is_(None))",
        back_populates="task",
        cascade="all, delete-orphan",
        order_by="Subtask.position",
    )
    tags       = relationship("Tag", secondary=task_tags, back_populates="tasks")
    recurrence = relationship("RecurrenceRule", back_populates="tasks")