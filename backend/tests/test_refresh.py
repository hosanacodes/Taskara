"""POST /auth/refresh."""
from datetime import datetime, timedelta, timezone

import pytest
from jose import jwt

from app.core.config import settings
from app.core.security import decode_token
from helpers import client, make_account, new_id


def token(user_id, kind="refresh", lasts=timedelta(hours=1), key=None):
    return jwt.encode(
        {"sub": user_id, "type": kind, "exp": datetime.now(timezone.utc) + lasts},
        key or settings.JWT_SECRET_KEY,
        algorithm=settings.JWT_ALGORITHM,
    )


def refresh(body):
    return client.post("/api/v1/auth/refresh", json=body)


def test_a_valid_token_returns_new_tokens():
    me = make_account()
    old = token(me.id)

    response = refresh({"refresh_token": old})

    assert response.status_code == 200
    body = response.json()
    access = decode_token(body["access_token"])
    renewal = decode_token(body["refresh_token"])
    assert (access["sub"], access["type"]) == (me.id, "access")
    assert (renewal["sub"], renewal["type"]) == (me.id, "refresh")
    assert renewal["exp"] > decode_token(old)["exp"]
    used = client.get(
        "/api/v1/auth/me",
        headers={"Authorization": f"Bearer {body['access_token']}"},
    )
    assert used.status_code == 200


@pytest.mark.parametrize("make", [
    lambda user_id: token(user_id, lasts=timedelta(seconds=-60)),
    lambda user_id: "not-a-token",
    lambda user_id: token(user_id, key="another secret"),
    lambda user_id: token(user_id, kind="access"),
], ids=["expired", "not a token", "wrongly signed", "an access token"])
def test_an_expired_or_invalid_token_is_401(make):
    me = make_account()

    response = refresh({"refresh_token": make(me.id)})

    assert response.status_code == 401


@pytest.mark.parametrize("body", [
    {}, {"refresh_token": ""}, {"refresh_token": None},
], ids=["no key", "empty", "null"])
def test_a_missing_token_is_400(body):
    assert refresh(body).status_code == 400


def test_a_deleted_account_is_401():
    gone = make_account(deleted_at=datetime.now(timezone.utc))

    assert refresh({"refresh_token": token(gone.id)}).status_code == 401


def test_an_account_that_no_longer_exists_is_401():
    assert refresh({"refresh_token": token(new_id())}).status_code == 401
