"""One user can never read or change another's records through push or pull."""
import json
from types import SimpleNamespace

from sqlalchemy import select

from app.models import Category, RecurrenceRule, Subtask, Tag, Task
from app.models.tag import task_tags
from app.services.database import SessionLocal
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
    ids,
    make_account,
    new_id,
    pull,
    push,
    rule_change,
    seed,
    stored,
    subtask_change,
    task_change,
)


def owner_with_records():
    """A user with one record of each kind, every name marked "secret"."""
    owner = make_account()
    category = a_category(owner, name="secret category")
    rule = a_rule(owner)
    tag = a_tag(owner, "secret-tag")
    task = a_task(
        owner, title="secret task", category_id=category.id, recurrence_id=rule.id)
    task.tags = [tag]
    subtask = a_subtask(task, title="secret step")
    seed(category, rule, tag, task, subtask)
    return SimpleNamespace(
        account=owner, category=category, rule=rule, tag=tag, task=task,
        subtask=subtask)


def snapshot(theirs):
    """Everything about the owner's records that a change could touch."""
    task = stored(Task, theirs.task.id)
    category = stored(Category, theirs.category.id)
    subtask = stored(Subtask, theirs.subtask.id)
    rule = stored(RecurrenceRule, theirs.rule.id)
    tag = stored(Tag, theirs.tag.id)
    with SessionLocal() as db:
        links = db.execute(
            select(task_tags.c.tag_id).where(task_tags.c.task_id == task.id)
        ).scalars().all()
    return (
        (task.user_id, task.title, task.deleted_at, task.server_updated_at),
        (category.user_id, category.name, category.deleted_at,
         category.server_updated_at),
        (subtask.task_id, subtask.title, subtask.deleted_at,
         subtask.server_updated_at),
        (rule.user_id, rule.frequency),
        (tag.user_id, tag.name),
        links,
    )


def test_writes_aimed_at_anothers_records_are_refused():
    theirs = owner_with_records()
    before = snapshot(theirs)
    intruder = make_account()
    mine = a_task(intruder)
    seed(mine)

    results = push(
        intruder,
        task_change("update", theirs.task.id, updated=at(60)),
        category_change("update", theirs.category.id, updated=at(60)),
        subtask_change("update", theirs.subtask.id, mine.id, updated=at(60)),
        subtask_change("update", theirs.subtask.id, theirs.task.id, updated=at(60)),
        rule_change("update", theirs.rule.id, frequency="weekly"),
        task_change("update", mine.id, updated=at(60), recurrence_id=theirs.rule.id),
        task_change("update", mine.id, updated=at(60), category_id=theirs.category.id),
        change("tag", "create", theirs.tag.id, name="taken"),
    )

    assert [(r["status"], r["error"]) for r in results] == [
        ("error", "Could not apply change"),
        ("error", "Could not apply change"),
        ("error", "Subtask belongs to another task"),
        ("error", "Task not found"),
        ("error", "Recurrence rule not found"),
        ("error", "Recurrence rule not found"),
        ("error", "Category not found"),
        ("error", "Could not apply change"),
    ]
    assert "secret" not in json.dumps(results)
    assert snapshot(theirs) == before
    assert stored(Task, mine.id).title == "Mine"


def test_deletes_aimed_at_anothers_records_change_nothing():
    theirs = owner_with_records()
    before = snapshot(theirs)
    intruder = make_account()

    results = push(
        intruder,
        change("task", "delete", theirs.task.id),
        change("category", "delete", theirs.category.id),
        change("subtask", "delete", theirs.subtask.id),
        change("tag", "delete", theirs.tag.id),
        change("recurrence_rule", "delete", theirs.rule.id),
    )

    # For the caller an absent record counts as deleted; rules take no delete.
    assert [r["status"] for r in results] == ["ok"] * 4 + ["error"]
    assert "secret" not in json.dumps(results)
    assert snapshot(theirs) == before


def test_the_pull_returns_only_the_callers_records():
    theirs = owner_with_records()
    me = make_account()
    mine = a_task(me)
    seed(mine)

    got = pull(me, START)

    assert ids(got["tasks"]) == {mine.id}
    for key in ("categories", "subtasks", "tags", "recurrence_rules"):
        assert got[key] == [], key
    assert "secret" not in json.dumps(got)
    # The records are there for their owner, so the filter is what hid them.
    own = pull(theirs.account, START)
    assert ids(own["tasks"]) == {theirs.task.id}
    assert ids(own["subtasks"]) == {theirs.subtask.id}


def test_a_tag_name_never_links_anothers_tag():
    theirs = owner_with_records()
    before = snapshot(theirs)
    me, task_id = make_account(), new_id()

    [result] = push(me, task_change("create", task_id, tag_names=["secret-tag"]))

    assert result["status"] == "ok"
    [tag] = result["data"]["tags"]
    assert tag["name"] == "secret-tag"
    assert tag["id"] != theirs.tag.id
    assert stored(Tag, tag["id"]).user_id == me.id
    assert snapshot(theirs) == before
