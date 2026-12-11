"""A pushed sub-task whose task is missing or deleted."""
import pytest

from app.models import Subtask
from helpers import (
    a_subtask,
    a_task,
    at,
    make_account,
    new_id,
    push,
    seed,
    stored,
    subtask_change,
)


@pytest.mark.parametrize("operation", ["create", "update"])
def test_a_missing_task_is_task_not_found(operation):
    me, subtask_id = make_account(), new_id()

    [result] = push(me, subtask_change(operation, subtask_id, new_id()))

    assert (result["status"], result["error"]) == ("error", "Task not found")
    assert stored(Subtask, subtask_id) is None


def test_another_users_task_is_task_not_found():
    me, subtask_id = make_account(), new_id()
    theirs = a_task(make_account())
    seed(theirs)

    [result] = push(me, subtask_change("create", subtask_id, theirs.id))

    assert (result["status"], result["error"]) == ("error", "Task not found")
    assert stored(Subtask, subtask_id) is None


def test_a_new_subtask_of_a_deleted_task_is_ok_and_not_stored():
    me, subtask_id = make_account(), new_id()
    task = a_task(me, deleted_at=at())
    seed(task)

    [result] = push(me, subtask_change("create", subtask_id, task.id))

    assert result["status"] == "ok"
    assert result["data"]["task_deleted"] is True
    assert stored(Subtask, subtask_id) is None


def test_a_change_to_a_subtask_of_a_deleted_task_is_ok_and_not_stored():
    me = make_account()
    task = a_task(me, deleted_at=at())
    subtask = a_subtask(task)
    seed(task, subtask)
    before = stored(Subtask, subtask.id)

    [result] = push(me, subtask_change("update", subtask.id, task.id))

    assert result["status"] == "ok"
    assert result["data"]["task_deleted"] is True
    after = stored(Subtask, subtask.id)
    assert after.title == "Mine"
    assert after.server_updated_at == before.server_updated_at
