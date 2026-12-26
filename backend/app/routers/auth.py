from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.core.deps import get_current_user
from app.core.security import (
    create_access_token,
    create_refresh_token,
    hash_password,
    verify_password,
)
from app.db.session import get_db
from app.models.address import Address
from app.models.user import User
from app.schemas.auth import (
    LoginIn,
    RegisterIn,
    TokenOut,
    UpdateProfileIn,
    UserOut,
)

router = APIRouter(prefix="/auth", tags=["auth"])



@router.post("/register", response_model=UserOut, status_code=status.HTTP_201_CREATED)
def register(body: RegisterIn, db: Session = Depends(get_db)):
    if db.query(User).filter(User.email == body.email).first():
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Email already registered",
        )

    address = None
    if body.address:
        address = Address(**body.address.model_dump())
        db.add(address)
        db.flush()

    user = User(
        name=body.name,
        email=body.email,
        password_hash=hash_password(body.password),
        address_id=address.id if address else None,
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    return user



@router.post("/login", response_model=TokenOut)
def login(body: LoginIn, db: Session = Depends(get_db)):
    user = db.query(User).filter(User.email == body.email).first()

    if not user or not verify_password(body.password, user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid email or password",
        )

    return TokenOut(
        access_token=create_access_token(str(user.guid)),
        refresh_token=create_refresh_token(str(user.guid)),
    )



@router.get("/me", response_model=UserOut)
def me(current_user: User = Depends(get_current_user)):
    return current_user

@router.patch("/me", response_model=UserOut)
def update_me(
    body: UpdateProfileIn,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    if body.name is not None:
        current_user.name = body.name

    if body.address is not None:
        if current_user.address_id:
            addr = db.get(Address, current_user.address_id)
            if addr:
                addr.city    = body.address.city
                addr.state   = body.address.state
                addr.country = body.address.country
        else:
            addr = Address(**body.address.model_dump())
            db.add(addr)
            db.flush()
            current_user.address_id = addr.id

    db.commit()
    db.refresh(current_user)
    return current_user