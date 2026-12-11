import uuid
from sqlalchemy import Column, String, Integer, Boolean, DateTime, ForeignKey, func
from sqlalchemy.orm import relationship
from app.services.database import Base


class Subtask(Base):
    __tablename__ = "subtasks"

    id         = Column(String, primary_key=True, default=lambda: str(uuid.uuid4()))
    task_id    = Column(String, ForeignKey("tasks.id"), nullable=False, index=True)
    title      = Column(String, nullable=False)
    is_done    = Column(Boolean, nullable=False, default=False)
    position   = Column(Integer, nullable=False, default=0)     # display order
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False, index=True)
    deleted_at = Column(DateTime(timezone=True), nullable=True)      # soft delete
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
    task = relationship("Task", back_populates="subtasks")