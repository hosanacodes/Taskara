import uuid
from sqlalchemy import Column, String, ForeignKey, Table
from sqlalchemy.orm import relationship
from app.services.database import Base


# Junction table — task_tags (many-to-many between tasks and tags)
task_tags = Table(
    "task_tags",
    Base.metadata,
    Column("task_id", String, ForeignKey("tasks.id"), primary_key=True),
    Column("tag_id",  String, ForeignKey("tags.id"),  primary_key=True),
)


class Tag(Base):
    __tablename__ = "tags"

    id      = Column(String, primary_key=True, default=lambda: str(uuid.uuid4()))
    user_id = Column(String, ForeignKey("users.id"), nullable=False)
    name    = Column(String, nullable=False)

    # Relationships
    user  = relationship("User", back_populates="tags")
    tasks = relationship("Task", secondary=task_tags, back_populates="tags")