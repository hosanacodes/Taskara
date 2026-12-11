"""
The conflict rule: the latest edit wins by the device's updated_at, and a delete
beats an edit.
"""
import pytest

from app.models import Category, Subtask, Task
from helpers import (
    a_category,
    a_subtask,
    a_task,
    at,
    category_change,
    make_account,
    parse,
    push,
    seed,
    stored,
    subtask_change,
    task_change,
)

KINDS = ["task", "category", "subtask"]
MODELS = {"task": Task, "category": Category, "subtask": Subtask}


def record(kind, account, **columns):
    """
    A stored record named "Mine", updated at at(). Returns its id and a function
    making a change of it.
    """
    if kind == "category":
        category = a_category(account, **columns)
        seed(category)
        return category.id, lambda operation, name, updated: category_change(
            operation, category.id, updated=updated, name=name)
    if kind == "task":
        task = a_task(account, **columns)
        seed(task)
        return task.id, lambda operation, name, updated: task_change(
            operation, task.id, updated=updated, title=name)
    task = a_task(account)
    subtask = a_subtask(task, **columns)
    seed(task, subtask)
    return subtask.id, lambda operation, name, updated: subtask_change(
        operation, subtask.id, task.id, updated=updated, title=name)


def name_key(kind):
    return "name" if kind == "category" else "title"


@pytest.mark.parametrize("kind", KINDS)
def test_a_strictly_newer_update_wins(kind):
    me = make_account()
    entity_id, edit = record(kind, me)
    before = stored(MODELS[kind], entity_id)

    [result] = push(me, edit("update", "Phone", at(milliseconds=1)))

    assert result["status"] == "ok"
    assert "server_newer" not in result
    after = stored(MODELS[kind], entity_id)
    assert getattr(after, name_key(kind)) == "Phone"
    assert after.updated_at == at(milliseconds=1)
    assert after.server_updated_at > before.server_updated_at


@pytest.mark.parametrize("updated", [at(), at(-5)], ids=["equal", "older"])
@pytest.mark.parametrize("kind", KINDS)
def test_an_update_that_is_not_newer_gets_the_server_copy(kind, updated):
    me = make_account()
    entity_id, edit = record(kind, me)
    before = stored(MODELS[kind], entity_id)

    [result] = push(me, edit("update", "Phone", updated))

    assert result["status"] == "ok"
    assert result["server_newer"] is True
    assert result["data"]["id"] == entity_id
    assert result["data"][name_key(kind)] == "Mine"
    assert parse(result["data"]["updated_at"]) == at()
    after = stored(MODELS[kind], entity_id)
    assert getattr(after, name_key(kind)) == "Mine"
    assert after.updated_at == at()
    assert after.server_updated_at == before.server_updated_at


@pytest.mark.parametrize("kind", KINDS)
def test_a_delete_applies_whatever_the_times(kind):
    me = make_account()
    # Stored with an edit from far ahead of the delete.
    entity_id, edit = record(kind, me, updated_at=at(days=365))

    [result] = push(me, edit("delete", "Phone", at(-60)))

    assert result["status"] == "ok"
    assert stored(MODELS[kind], entity_id).deleted_at is not None


@pytest.mark.parametrize("kind", KINDS)
def test_a_later_edit_does_not_undo_a_delete(kind):
    me = make_account()
    entity_id, edit = record(kind, me, deleted_at=at())

    [result] = push(me, edit("update", "Phone", at(days=1)))

    assert result["status"] == "ok"
    assert stored(MODELS[kind], entity_id).deleted_at == at()
