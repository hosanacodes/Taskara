"""One push of several changes."""
from sqlalchemy import select

from app.models import Category, Subtask, Tag, Task
from app.services.database import SessionLocal
from helpers import (
    category_change,
    change,
    make_account,
    new_id,
    push,
    stored,
    subtask_change,
    task_change,
)


def test_refused_changes_do_not_undo_the_others():
    me = make_account()
    first, no_category, broken, category, orphan, unknown, last = (
        new_id() for _ in range(7))

    results = push(
        me,
        task_change("create", first, title="First"),
        task_change("create", no_category, category_id=new_id()),
        # The database itself refuses this one: a title cannot be null.
        task_change("create", broken, title=None, tag_names=["left-over"]),
        category_change("create", category, name="Home"),
        subtask_change("create", orphan, new_id()),
        change("nonsense", "create", unknown),
        task_change("create", last, title="Last"),
    )

    assert [(r["status"], r.get("error")) for r in results] == [
        ("ok", None),
        ("error", "Category not found"),
        ("error", "Could not apply change"),
        ("ok", None),
        ("error", "Task not found"),
        ("error", "Unknown entity type: nonsense"),
        ("ok", None),
    ]
    assert stored(Task, first).title == "First"
    assert stored(Task, last).title == "Last"
    assert stored(Category, category).name == "Home"
    assert stored(Task, no_category) is None
    assert stored(Task, broken) is None
    assert stored(Subtask, orphan) is None
    # Nothing of a refused change stays, the tags it named included.
    with SessionLocal() as db:
        assert db.scalars(select(Tag).where(Tag.user_id == me.id)).all() == []


def test_a_change_can_build_on_one_before_it():
    me = make_account()
    category, task, subtask = new_id(), new_id(), new_id()

    results = push(
        me,
        category_change("create", category),
        task_change("create", task, category_id=category),
        subtask_change("create", subtask, task),
    )

    assert [r["status"] for r in results] == ["ok"] * 3
    assert stored(Task, task).category_id == category
    assert stored(Subtask, subtask).task_id == task
