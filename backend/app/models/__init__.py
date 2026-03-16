# Import all models here so SQLAlchemy registers them
# before Alembic runs migrations

from app.models.user import User
from app.models.category import Category
from app.models.tag import Tag, task_tags
from app.models.recurrence import RecurrenceRule
from app.models.subtask import Subtask
from app.models.task import Task