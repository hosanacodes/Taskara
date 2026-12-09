import uuid
from datetime import datetime, timezone
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from google.oauth2 import id_token
from google.auth.transport import requests as google_requests

from app.services.database import get_db
from app.core.config import settings
from app.core.security import (
    hash_password,
    verify_password,
    create_access_token,
    create_refresh_token,
    decode_token,
)
from app.core.dependencies import get_current_user
from app.models.user import User
from app.services.account_purge import is_expired, purge_user
from app.services.default_categories import add_default_categories
from app.schemas.user import (
    NAME_MAX_LENGTH,
    AuthResponse,
    TokenResponse,
    UserCreate,
    UserRegister,
    UserResponse,
)

router = APIRouter(prefix="/auth", tags=["auth"])

# Answer to a register with the email of an account that is deleted but can
# still be restored.
ACCOUNT_DELETED_DETAIL = "This account was deleted. Sign in to restore it."


# ── Helpers ───────────────────────────────────────────────────────────────────

def _build_token_response(user_id: str) -> TokenResponse:
    """Generate and return both tokens for a given user id."""
    return TokenResponse(
        access_token=create_access_token(user_id),
        refresh_token=create_refresh_token(user_id),
    )


def _build_auth_response(user: User, restored: bool = False) -> AuthResponse:
    """
    Both tokens plus the user's display name (null when unknown). [restored]
    marks a sign-in that brought back a deleted account.
    """
    return AuthResponse(
        access_token=create_access_token(user.id),
        refresh_token=create_refresh_token(user.id),
        name=user.name,
        restored=restored,
    )


def _google_display_name(raw) -> str | None:
    """Trim Google's `name` claim to the same shape as a registered name."""
    if not isinstance(raw, str):
        return None
    return raw.strip()[:NAME_MAX_LENGTH].strip() or None


# ── Google OAuth ──────────────────────────────────────────────────────────────

@router.post("/google", response_model=AuthResponse)
def google_login(payload: dict, db: Session = Depends(get_db)):
    """
    Exchange a Google ID token for Taskara JWT tokens.
    Flutter sends: { "id_token": "<google id token>" }
    """
    id_token_str = payload.get("id_token")
    if not id_token_str:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="id_token is required",
        )

    # Verify the token with Google
    try:
        google_user = id_token.verify_oauth2_token(
            id_token_str,
            google_requests.Request(),
            settings.GOOGLE_CLIENT_ID,
        )
    except ValueError:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid Google token",
        )

    google_id = google_user.get("sub")      # Google's unique user ID
    email = google_user.get("email")
    name = _google_display_name(google_user.get("name"))

    # Find existing user or create a new one. A deleted user is found too.
    user = db.query(User).filter(User.google_id == google_id).first()
    restored = False
    if user is not None and user.deleted_at is not None:
        if is_expired(user):
            # Past the grace period: the account is gone, so this is a new user.
            purge_user(db, user.id)
            user = None
        else:
            # Inside it: signing in brings the account back.
            user.deleted_at = None
            restored = True

    if not user:
        user = User(
            id=str(uuid.uuid4()),
            email=email,
            google_id=google_id,
            name=name,
        )
        db.add(user)
        add_default_categories(db, user.id)
        db.commit()
        db.refresh(user)
    else:
        # Fill in a missing name only; a stored name is never overwritten.
        if not user.name and name:
            user.name = name
        if restored or db.is_modified(user):
            db.commit()
            db.refresh(user)

    return _build_auth_response(user, restored=restored)


# ── Email / Password Register ─────────────────────────────────────────────────

@router.post("/register", response_model=AuthResponse, status_code=status.HTTP_201_CREATED)
def register(user_in: UserRegister, db: Session = Depends(get_db)):
    """Create a new account with email and password."""
    if not user_in.email or not user_in.password:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Email and password are required",
        )

    # Check if email is already taken
    existing = db.query(User).filter(User.email == user_in.email).first()
    if existing and existing.deleted_at is not None:
        if is_expired(existing):
            # Past the grace period: the account is gone and the email is free.
            purge_user(db, existing.id)
            existing = None
        else:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=ACCOUNT_DELETED_DETAIL,
            )
    if existing:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="An account with this email already exists",
        )

    user = User(
        id=str(uuid.uuid4()),
        email=user_in.email,
        password=hash_password(user_in.password),
        name=user_in.name,
    )
    db.add(user)
    add_default_categories(db, user.id)
    db.commit()
    db.refresh(user)

    return _build_auth_response(user)


# ── Email / Password Login ────────────────────────────────────────────────────

@router.post("/login", response_model=AuthResponse)
def login(user_in: UserCreate, db: Session = Depends(get_db)):
    """
    Login with email and password. A deleted account is found too: past the
    grace period it is purged and the email counts as unknown; inside it, the
    right password brings the account back.
    """
    user = db.query(User).filter(User.email == user_in.email).first()

    restoring = False
    if user is not None and user.deleted_at is not None:
        if is_expired(user):
            purge_user(db, user.id)
            user = None
        else:
            restoring = True

    if not user or not user.password:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid email or password",
        )

    if not verify_password(user_in.password, user.password):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid email or password",
        )

    if restoring:
        user.deleted_at = None
        db.commit()
        db.refresh(user)

    return _build_auth_response(user, restored=restoring)


# ── Current User ──────────────────────────────────────────────────────────────

@router.get("/me", response_model=UserResponse)
def read_me(current_user: User = Depends(get_current_user)):
    """Return the caller's own user. Requires a valid access token."""
    return current_user


# ── Refresh Token ─────────────────────────────────────────────────────────────

@router.post("/refresh", response_model=TokenResponse)
def refresh_token(payload: dict, db: Session = Depends(get_db)):
    """
    Exchange a valid refresh token for a new access + refresh token pair.
    Flutter sends: { "refresh_token": "<token>" }
    """
    token = payload.get("refresh_token")
    if not token:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="refresh_token is required",
        )

    decoded = decode_token(token)

    if decoded is None or decoded.get("type") != "refresh":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired refresh token",
        )

    user_id = decoded.get("sub")
    user = db.query(User).filter(
        User.id == user_id,
        User.deleted_at.is_(None),
    ).first()

    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="User not found",
        )

    return _build_token_response(user.id)


# ── Delete Account ────────────────────────────────────────────────────────────

@router.delete("/account", status_code=status.HTTP_204_NO_CONTENT)
def delete_account(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Soft-delete the current user's account.
    Data is fully removed after a 30-day grace period (per SRS).
    """
    current_user.deleted_at = datetime.now(timezone.utc)
    db.commit()