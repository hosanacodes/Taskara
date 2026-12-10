import asyncio
import logging
from datetime import datetime, timedelta, timezone
from typing import Optional

from sqlalchemy import delete, or_, select
from sqlalchemy.orm import Session

from app.core.config import settings
from app.models.category import Category
from app.models.recurrence import RecurrenceRule
from app.models.subtask import Subtask
from app.models.tag import Tag, task_tags
from app.models.task import Task
from app.models.user import User
from app.services.database import SessionLocal

# Only counts and user ids are logged here: never an email or a name.
logger = logging.getLogger(__name__)

# The one line per scheduled run goes to uvicorn's logger: the app sets up no
# logging of its own, so an INFO line on [logger] is not shown by the server.
run_logger = logging.getLogger("uvicorn.error")

# Shortest wait between two runs, so a zero or negative setting cannot spin.
_MIN_INTERVAL_SECONDS = 1.0


def _grace_period() -> timedelta:
    return timedelta(days=settings.ACCOUNT_DELETE_GRACE_DAYS)


def _aware(moment: datetime) -> datetime:
    """[moment] with a zone: one without is taken as UTC."""
    return moment if moment.tzinfo is not None else moment.replace(tzinfo=timezone.utc)


def is_expired(user: User, now: Optional[datetime] = None) -> bool:
    """
    True when [user] was deleted more than the grace period before [now]
    (default: now). A user who is not deleted is never expired.
    """
    if user.deleted_at is None:
        return False
    now = _aware(now) if now is not None else datetime.now(timezone.utc)
    return now - _aware(user.deleted_at) > _grace_period()


def purge_user(db: Session, user_id: str) -> dict[str, int]:
    """
    Permanently delete [user_id] and everything the user owns, in one
    transaction, and return how many rows went from each table.

    This does not look at deleted_at: the caller decides that the user is due.
    The deletes are explicit statements, children before parents:
    task_tags, subtasks, tasks, recurrence_rules, tags, categories, users.
    Soft-deleted rows go too. On any error the transaction is rolled back and
    the error is raised again. Anything else pending in [db] is committed
    with it.
    """
    tasks = Task.__table__
    tags = Tag.__table__
    task_ids = select(tasks.c.id).where(tasks.c.user_id == user_id)
    tag_ids = select(tags.c.id).where(tags.c.user_id == user_id)

    counts: dict[str, int] = {}
    try:
        counts["task_tags"] = db.execute(
            delete(task_tags).where(or_(
                task_tags.c.task_id.in_(task_ids),
                task_tags.c.tag_id.in_(tag_ids),
            ))
        ).rowcount
        counts["subtasks"] = db.execute(
            delete(Subtask.__table__).where(Subtask.__table__.c.task_id.in_(task_ids))
        ).rowcount
        counts["tasks"] = db.execute(
            delete(tasks).where(tasks.c.user_id == user_id)
        ).rowcount
        counts["recurrence_rules"] = db.execute(
            delete(RecurrenceRule.__table__)
            .where(RecurrenceRule.__table__.c.user_id == user_id)
        ).rowcount
        counts["tags"] = db.execute(
            delete(tags).where(tags.c.user_id == user_id)
        ).rowcount
        counts["categories"] = db.execute(
            delete(Category.__table__).where(Category.__table__.c.user_id == user_id)
        ).rowcount
        counts["users"] = db.execute(
            delete(User.__table__).where(User.__table__.c.id == user_id)
        ).rowcount
        db.commit()
    except Exception:
        db.rollback()
        logger.exception("Purging user %s failed", user_id)
        raise

    logger.info("Purged user %s: %s", user_id, counts)
    return counts


def purge_expired(db: Session, now: Optional[datetime] = None) -> int:
    """
    Purge every user deleted more than the grace period before [now] (default:
    now), each in its own transaction. A user whose purge fails is skipped
    (it is rolled back and logged by purge_user) and the rest go on. Returns
    the number of users purged.
    """
    now = _aware(now) if now is not None else datetime.now(timezone.utc)
    cutoff = now - _grace_period()
    due = list(db.execute(
        select(User.id).where(
            User.deleted_at.is_not(None),
            User.deleted_at < cutoff,
        )
    ).scalars())

    purged = 0
    for user_id in due:
        try:
            purge_user(db, user_id)
        except Exception:
            continue
        purged += 1

    logger.info("Purged %d of %d expired accounts", purged, len(due))
    return purged


def _purge_once() -> int:
    """One run in its own session. Blocking: call it from a worker thread."""
    db = SessionLocal()
    try:
        return purge_expired(db)
    finally:
        db.close()


async def run_purge_loop() -> None:
    """
    Purge expired accounts now, then every ACCOUNT_PURGE_INTERVAL_HOURS, until
    cancelled. Each run is in a worker thread, so requests are not held up. A
    run that fails is logged by exception type only (the message can name the
    database host) and the loop goes on to the next run.
    """
    while True:
        try:
            purged = await asyncio.to_thread(_purge_once)
            run_logger.info("Account purge run: %d expired accounts purged", purged)
        except Exception as exc:
            run_logger.error("Account purge run failed: %s", type(exc).__name__)
        await asyncio.sleep(
            max(_MIN_INTERVAL_SECONDS, settings.ACCOUNT_PURGE_INTERVAL_HOURS * 3600)
        )
