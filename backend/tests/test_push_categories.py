"""The category a pushed task points at."""
import pytest

from app.models import Task
from helpers import (
    a_category,
    a_task,
    at,
    make_account,
    new_id,
    push,
    seed,
    stored,
    task_change,
)


def test_the_users_live_category_is_stored():
    me, task_id = make_account(), new_id()
    category = a_category(me)
    seed(category)

    [result] = push(me, task_change("create", task_id, category_id=category.id))

    assert result["status"] == "ok"
    assert stored(Task, task_id).category_id == category.id


def test_a_new_task_with_the_users_deleted_category_gets_none():
    me, task_id = make_account(), new_id()
    category = a_category(me, deleted_at=at())
    seed(category)

    [result] = push(me, task_change("create", task_id, category_id=category.id))

    assert result["status"] == "ok"
    assert result["data"]["category_id"] is None
    assert stored(Task, task_id).category_id is None


def test_a_task_moved_to_the_users_deleted_category_gets_none():
    me = make_account()
    live = a_category(me)
    deleted = a_category(me, deleted_at=at())
    task = a_task(me, category_id=live.id)
    seed(live, deleted, task)

    [result] = push(me, task_change("update", task.id, category_id=deleted.id))

    assert result["status"] == "ok"
    assert result["data"]["category_id"] is None
    assert stored(Task, task.id).category_id is None


@pytest.mark.parametrize("whose", ["unknown", "another user's", "another user's deleted"])
def test_a_category_that_is_not_the_users_is_refused(whose):
    me, new_task = make_account(), new_id()
    task = a_task(me)
    seed(task)
    category_id = new_id()
    if whose != "unknown":
        other = a_category(
            make_account(), deleted_at=at() if whose.endswith("deleted") else None)
        seed(other)
        category_id = other.id

    results = push(
        me,
        task_change("create", new_task, category_id=category_id),
        task_change("update", task.id, category_id=category_id),
    )

    assert [(r["status"], r["error"]) for r in results] == [
        ("error", "Category not found")] * 2
    assert stored(Task, new_task) is None
    row = stored(Task, task.id)
    assert (row.title, row.category_id) == ("Mine", None)


def test_an_update_keeping_the_stored_category_is_accepted():
    me = make_account()
    category = a_category(me)
    task = a_task(me, category_id=category.id)
    seed(category, task)

    [result] = push(me, task_change("update", task.id, category_id=category.id))

    assert result["status"] == "ok"
    row = stored(Task, task.id)
    assert (row.title, row.category_id) == ("Phone", category.id)


def test_an_update_keeping_a_deleted_category_keeps_it():
    """The category already stored on the task stays, even once deleted."""
    me = make_account()
    category = a_category(me, deleted_at=at())
    task = a_task(me, category_id=category.id)
    seed(category, task)

    [result] = push(me, task_change("update", task.id, category_id=category.id))

    assert result["status"] == "ok"
    row = stored(Task, task.id)
    assert (row.title, row.category_id) == ("Phone", category.id)
