"""Recurrence rules carry no updated_at: the latest change received wins."""
from app.models import RecurrenceRule
from helpers import at, make_account, new_id, push, rule_change, stored


def test_each_change_received_replaces_the_rule():
    me, rule_id = make_account(), new_id()
    push(me, rule_change("create", rule_id, created_at=at().isoformat()))

    # Times that claim to be older than what is stored change nothing.
    older = at(days=-100).isoformat()
    [result] = push(me, rule_change(
        "update", rule_id, frequency="weekly", interval=2, days_of_week=["mon"],
        created_at=older, updated_at=older))

    assert result["status"] == "ok"
    row = stored(RecurrenceRule, rule_id)
    assert (row.frequency, row.interval, row.days_of_week) == ("weekly", 2, ["mon"])

    # A create sent again is a change like any other.
    push(me, rule_change("create", rule_id, frequency="monthly", day_of_month=3))

    row = stored(RecurrenceRule, rule_id)
    assert (row.frequency, row.interval, row.days_of_week, row.day_of_month) == (
        "monthly", 1, None, 3)
    assert row.created_at == at()


def test_the_later_of_two_changes_in_one_push_wins():
    me, rule_id = make_account(), new_id()

    results = push(
        me,
        rule_change("create", rule_id, max_count=3),
        rule_change("update", rule_id, max_count=9),
    )

    assert [r["status"] for r in results] == ["ok", "ok"]
    assert stored(RecurrenceRule, rule_id).max_count == 9
