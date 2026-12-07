import uuid
from sqlalchemy import Column, String, DateTime, ForeignKey, func
from sqlalchemy.orm import relationship
from app.services.database import Base


class Category(Base):
    __tablename__ = "categories"

    id         = Column(String, primary_key=True, default=lambda: str(uuid.uuid4()))
    user_id    = Column(String, ForeignKey("users.id"), nullable=False)
    name       = Column(String, nullable=False)
    colour     = Column(String, nullable=False)         # hex string e.g. '#FF6B6B'
    icon       = Column(String, nullable=True)          # free text chosen by the app; null when none
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)
    deleted_at = Column(DateTime(timezone=True), nullable=True)

    # Relationships
    user  = relationship("User", back_populates="categories")
    tasks = relationship("Task", back_populates="category", lazy="dynamic")