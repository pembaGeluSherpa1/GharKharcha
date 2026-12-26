import uuid

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.deps import get_current_user
from app.db.session import get_db
from app.models.household import Household, HouseholdMember
from app.models.user import User
from app.schemas.household import (
    AddMemberIn,
    HouseholdIn,
    HouseholdOut,
    MemberOut,
    UpdateRoleIn,
)

router = APIRouter(prefix="/households", tags=["households"])


# ── Internal helpers ──────────────────────────────────────────────────────────

def _get_household_or_404(household_id: uuid.UUID, db: Session) -> Household:
    hh = db.get(Household, household_id)
    if not hh:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Household not found")
    return hh


def _get_membership_or_404(household_id: uuid.UUID, user_id: uuid.UUID, db: Session) -> HouseholdMember:
    m = (
        db.query(HouseholdMember)
        .filter_by(household_id=household_id, user_id=user_id)
        .first()
    )
    if not m:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Member not found")
    return m


def _require_admin(household_id: uuid.UUID, current_user: User, db: Session) -> None:
    membership = (
        db.query(HouseholdMember)
        .filter_by(household_id=household_id, user_id=current_user.guid)
        .first()
    )
    if not membership or membership.member_role != "ADMIN":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only ADMIN members can perform this action",
        )


def _member_out(m: HouseholdMember) -> MemberOut:
    return MemberOut(
        user_id=m.user_id,
        member_role=m.member_role,
        joined_at=m.joined_at,
        name=m.user.name,
        email=m.user.email,
    )


# ── POST /households — create household ──────────────────────────────────────

@router.post("", response_model=HouseholdOut, status_code=status.HTTP_201_CREATED)
def create_household(
    body: HouseholdIn,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    hh = Household(name=body.name, created_by_id=current_user.guid)
    db.add(hh)
    db.flush()

    # Creator is automatically added as ADMIN
    db.add(HouseholdMember(
        household_id=hh.guid,
        user_id=current_user.guid,
        member_role="ADMIN",
    ))
    db.commit()
    db.refresh(hh)
    return hh


# ── GET /households — list households the current user belongs to ─────────────

@router.get("", response_model=list[HouseholdOut])
def list_my_households(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    memberships = (
        db.query(HouseholdMember)
        .filter_by(user_id=current_user.guid)
        .all()
    )
    return [m.household for m in memberships]


# ── GET /households/{id} — get one household ──────────────────────────────────

@router.get("/{household_id}", response_model=HouseholdOut)
def get_household(
    household_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    hh = _get_household_or_404(household_id, db)
    # Must be a member to view
    _get_membership_or_404(household_id, current_user.guid, db)
    return hh


# ── GET /households/{id}/members — list members ───────────────────────────────

@router.get("/{household_id}/members", response_model=list[MemberOut])
def list_members(
    household_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    _get_household_or_404(household_id, db)
    _get_membership_or_404(household_id, current_user.guid, db)

    members = db.query(HouseholdMember).filter_by(household_id=household_id).all()
    return [_member_out(m) for m in members]


# ── POST /households/{id}/members — add a member (ADMIN only) ────────────────

@router.post(
    "/{household_id}/members",
    response_model=MemberOut,
    status_code=status.HTTP_201_CREATED,
)
def add_member(
    household_id: uuid.UUID,
    body: AddMemberIn,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    _get_household_or_404(household_id, db)
    _require_admin(household_id, current_user, db)

    # Verify the target user exists
    target = db.get(User, body.user_id)
    if not target:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="User not found")

    member = HouseholdMember(
        household_id=household_id,
        user_id=body.user_id,
        member_role=body.member_role,
    )
    db.add(member)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="User is already a member of this household",
        )
    db.refresh(member)
    return _member_out(member)


# ── PATCH /households/{id}/members/{user_id} — change role (ADMIN only) ───────

@router.patch("/{household_id}/members/{user_id}", response_model=MemberOut)
def update_member_role(
    household_id: uuid.UUID,
    user_id: uuid.UUID,
    body: UpdateRoleIn,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    _get_household_or_404(household_id, db)
    _require_admin(household_id, current_user, db)

    member = _get_membership_or_404(household_id, user_id, db)
    member.member_role = body.member_role
    db.commit()
    db.refresh(member)
    return _member_out(member)


# ── DELETE /households/{id}/members/{user_id} — remove member (ADMIN only) ───

@router.delete("/{household_id}/members/{user_id}", status_code=status.HTTP_204_NO_CONTENT)
def remove_member(
    household_id: uuid.UUID,
    user_id: uuid.UUID,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    _get_household_or_404(household_id, db)
    _require_admin(household_id, current_user, db)

    member = _get_membership_or_404(household_id, user_id, db)
    db.delete(member)
    db.commit()
