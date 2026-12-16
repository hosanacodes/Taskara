"""The event fields of a pushed task: kind, end_at, is_all_day and location."""
from app.models import Task
from helpers import (
    a_task,
    at,
    make_account,
    new_id,
    parse,
    pull,
    push,
    seed,
    stored,
    task_change,
)


def an_event(account, **columns) -> Task:
    return a_task(account, **{
        "kind": "event", "end_at": at(60), "is_all_day": True,
        "location": "Library", **columns,
    })


def pulled(account) -> tuple:
    """The event fields of the account's only task, as a pull returns them."""
    [task] = pull(account, at())["tasks"]
    end_at = task["end_at"] and parse(task["end_at"])
    return task["kind"], end_at, task["is_all_day"], task["location"]


def test_an_event_is_created_and_pulled():
    me = make_account()

    [result] = push(me, task_change(
        "create", new_id(), kind="event", end_at=at(60).isoformat(),
        is_all_day=True, location="Library"))

    assert result["status"] == "ok"
    assert pulled(me) == ("event", at(60), True, "Library")


def test_a_create_without_the_event_fields_is_a_plain_task():
    me = make_account()

    [result] = push(me, task_change("create", new_id()))

    assert result["status"] == "ok"
    assert pulled(me) == ("task", None, False, None)


def test_a_create_with_an_unknown_kind_is_a_task():
    me, task_id = make_account(), new_id()

    [result] = push(me, task_change("create", task_id, kind="banana"))

    assert result["status"] == "ok"
    assert stored(Task, task_id).kind == "task"


def test_an_events_end_and_location_are_updated():
    me = make_account()
    event = an_event(me)
    seed(event)

    [result] = push(me, task_change(
        "update", event.id, end_at=at(90).isoformat(), location="Museum"))

    assert result["status"] == "ok"
    assert pulled(me) == ("event", at(90), True, "Museum")


def test_an_update_without_the_event_fields_leaves_them_alone():
    me = make_account()
    event = an_event(me)
    seed(event)

    [result] = push(me, task_change("update", event.id, title="Pack"))

    assert result["status"] == "ok"
    assert stored(Task, event.id).title == "Pack"
    assert pulled(me) == ("event", at(60), True, "Library")


def test_a_null_end_and_location_clear_them():
    me = make_account()
    event = an_event(me)
    seed(event)

    [result] = push(me, task_change("update", event.id, end_at=None, location=None))

    assert result["status"] == "ok"
    assert pulled(me) == ("event", None, True, None)
