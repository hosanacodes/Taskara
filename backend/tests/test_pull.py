"""
The pull: by the time the database stored each row, looking back 120 seconds.
Old stamps are written directly rather than waited for.
"""
from datetime import datetime, timedelta, timezone

from sqlalchemy import event

from app.routers import sync as sync_router
from app.services.database import engine
from helpers import (
    START,
    a_category,
    a_rule,
    a_subtask,
    a_tag,
    a_task,
    at,
    category_change,
    change,
    database_time,
    ids,
    make_account,
    new_id,
    parse,
    pull,
    push,
    seed,
    set_stored_at,
    subtask_change,
    task_change,
)


def test_rows_come_by_server_time_with_a_120_second_look_back():
    me = make_account()
    since = database_time()
    # Device times that say the opposite of the server's stamps.
    long_ago, far_ahead = since - timedelta(days=30), since + timedelta(days=30)
    parent = a_task(me, updated_at=far_ahead)
    inside = [
        a_task(me, updated_at=long_ago),
        a_category(me, updated_at=long_ago),
        a_subtask(parent, updated_at=long_ago),
    ]
    outside = [
        a_task(me, updated_at=far_ahead),
        a_category(me, updated_at=far_ahead),
        a_subtask(parent, updated_at=far_ahead),
    ]
    seed(parent, *inside, *outside)
    set_stored_at(since - timedelta(seconds=119), *inside)
    set_stored_at(since - timedelta(seconds=121), parent, *outside)

    got = pull(me, since)

    task, category, subtask = inside
    assert ids(got["tasks"]) == {task.id}
    assert ids(got["categories"]) == {category.id}
    assert ids(got["subtasks"]) == {subtask.id}


def test_changes_pushed_late_with_old_device_times_are_returned():
    me = make_account()
    existing = a_task(me, updated_at=START - timedelta(days=60))
    seed(existing)
    marker = database_time()
    set_stored_at(marker - timedelta(hours=1), existing)
    old = marker - timedelta(days=30)
    task, category, subtask = new_id(), new_id(), new_id()

    push(
        me,
        task_change("create", task, updated=old),
        category_change("create", category, updated=old),
        subtask_change("create", subtask, task, updated=old),
        task_change("update", existing.id, updated=old),
    )
    got = pull(me, marker)

    assert ids(got["tasks"]) == {task, existing.id}
    assert ids(got["categories"]) == {category}
    assert ids(got["subtasks"]) == {subtask}


def test_deleted_rows_are_returned_with_deleted_at():
    me = make_account()
    task = a_task(me)
    category = a_category(me)
    subtask = a_subtask(task)
    seed(task, category, subtask)
    marker = database_time()
    set_stored_at(marker - timedelta(hours=1), task, category, subtask)
    quiet = pull(me, marker)
    assert quiet["tasks"] == quiet["categories"] == quiet["subtasks"] == []

    push(
        me,
        change("subtask", "delete", subtask.id),
        change("task", "delete", task.id),
        change("category", "delete", category.id),
    )
    got = pull(me, marker)

    for key, row in (("tasks", task), ("categories", category), ("subtasks", subtask)):
        [record] = got[key]
        assert record["id"] == row.id
        assert record["deleted_at"] is not None, key


def test_tags_and_rules_are_returned_in_full():
    me = make_account()
    tags = [a_tag(me, "one"), a_tag(me, "two")]
    rules = [a_rule(me), a_rule(me, frequency="weekly")]
    task = a_task(me)
    seed(task, *tags, *rules)

    got = pull(me, database_time() + timedelta(days=1))

    assert got["tasks"] == []
    assert ids(got["tags"]) == {tag.id for tag in tags}
    assert ids(got["recurrence_rules"]) == {rule.id for rule in rules}


class _StoppedClock(datetime):
    """The app server's clock, set wrong."""

    @classmethod
    def now(cls, tz=None):
        return datetime(2001, 1, 1, tzinfo=timezone.utc)


def test_server_time_comes_from_the_database_clock(monkeypatch):
    me = make_account()
    monkeypatch.setattr(sync_router, "datetime", _StoppedClock)

    before = database_time()
    server_time = parse(pull(me, at())["server_time"])
    after = database_time()

    assert before <= server_time <= after


def test_server_time_is_read_before_the_rows():
    me = make_account()
    statements = []

    def keep(connection, cursor, statement, *rest):
        statements.append(statement)

    event.listen(engine, "before_cursor_execute", keep)
    try:
        pull(me, at())
    finally:
        event.remove(engine, "before_cursor_execute", keep)

    clock = next(i for i, s in enumerate(statements) if "clock_timestamp()" in s)
    for table in ("tasks", "categories", "tags", "recurrence_rules", "subtasks"):
        read = next(i for i, s in enumerate(statements) if f"FROM {table}" in s)
        assert clock < read, table
