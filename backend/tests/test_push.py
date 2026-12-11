"""Push: create, update and delete, each stored for the token's user."""
from app.models import Category, Subtask, Task
from helpers import (
    a_category,
    a_subtask,
    a_task,
    category_change,
    change,
    make_account,
    new_id,
    push,
    seed,
    stored,
    subtask_change,
    task_change,
)


def test_a_task_is_created_for_the_tokens_user():
    me, task_id = make_account(), new_id()

    [result] = push(me, task_change(
        "create", task_id, title="Pack", priority="high", user_id="someone-else"))

    assert result["status"] == "ok"
    assert result["data"]["user_id"] == me.id
    row = stored(Task, task_id)
    assert (row.user_id, row.title, row.priority) == (me.id, "Pack", "high")


def test_a_task_is_updated():
    me = make_account()
    task = a_task(me)
    seed(task)

    [result] = push(me, task_change(
        "update", task.id, title="Pack", status="done", user_id="someone-else"))

    assert result["status"] == "ok"
    row = stored(Task, task.id)
    assert (row.user_id, row.title, row.status) == (me.id, "Pack", "done")


def test_a_task_is_deleted_and_its_row_kept():
    me = make_account()
    task = a_task(me)
    seed(task)

    [result] = push(me, change("task", "delete", task.id))

    assert result["status"] == "ok"
    row = stored(Task, task.id)
    assert row.user_id == me.id
    assert row.deleted_at is not None


def test_a_category_is_created_for_the_tokens_user():
    me, category_id = make_account(), new_id()

    [result] = push(me, category_change(
        "create", category_id, name="Home", icon="grid", user_id="someone-else"))

    assert result["status"] == "ok"
    assert result["data"]["user_id"] == me.id
    row = stored(Category, category_id)
    assert (row.user_id, row.name, row.icon) == (me.id, "Home", "grid")


def test_a_category_is_updated():
    me = make_account()
    category = a_category(me)
    seed(category)

    [result] = push(me, category_change("update", category.id, name="Work"))

    assert result["status"] == "ok"
    row = stored(Category, category.id)
    assert (row.user_id, row.name, row.colour) == (me.id, "Work", "#445566")


def test_a_category_is_deleted_and_its_row_kept():
    me = make_account()
    category = a_category(me)
    seed(category)

    [result] = push(me, change("category", "delete", category.id))

    assert result["status"] == "ok"
    row = stored(Category, category.id)
    assert row.user_id == me.id
    assert row.deleted_at is not None


def test_a_subtask_is_created_under_the_users_task():
    me, subtask_id = make_account(), new_id()
    task = a_task(me)
    seed(task)

    [result] = push(me, subtask_change(
        "create", subtask_id, task.id, title="Passport", position=2))

    assert result["status"] == "ok"
    row = stored(Subtask, subtask_id)
    assert (row.task_id, row.title, row.position) == (task.id, "Passport", 2)


def test_a_subtask_is_updated():
    me = make_account()
    task = a_task(me)
    subtask = a_subtask(task)
    seed(task, subtask)

    [result] = push(me, subtask_change(
        "update", subtask.id, task.id, title="Tickets", is_done=True))

    assert result["status"] == "ok"
    row = stored(Subtask, subtask.id)
    assert (row.title, row.is_done) == ("Tickets", True)


def test_a_subtask_is_deleted_and_its_row_kept():
    me = make_account()
    task = a_task(me)
    subtask = a_subtask(task)
    seed(task, subtask)

    [result] = push(me, change("subtask", "delete", subtask.id))

    assert result["status"] == "ok"
    assert stored(Subtask, subtask.id).deleted_at is not None
