import uuid
from sqlalchemy import Column, String, DateTime, func
from sqlalchemy.orm import relationship
from app.services.database import Base


class User(Base):
    __tablename__ = "users"

    id         = Column(String, primary_key=True, default=lambda: str(uuid.uuid4()))
    email      = Column(String, unique=True, nullable=True)
    google_id  = Column(String, unique=True, nullable=True)
    password   = Column(String, nullable=True)          # null for Google OAuth users
    name       = Column(String, nullable=True)          # display name; null when unknown
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    deleted_at = Column(DateTime(timezone=True), nullable=True)

    # Relationships
    tasks      = relationship("Task", back_populates="user", lazy="dynamic")
    categories = relationship("Category", back_populates="user", lazy="dynamic")
    tags       = relationship("Tag", back_populates="user", lazy="dynamic")