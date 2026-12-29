"""Authentication API controllers"""
from fastapi import APIRouter, Depends, HTTPException, status
from datetime import datetime, timedelta
import pymysql

from app.models.auth_models import (
    RegisterRequest,
    LoginRequest,
    RefreshTokenRequest,
    AuthTokensResponse
)
from app.services.auth_service import (
    create_user,
    authenticate_user,
    create_access_token,
    create_refresh_token,
    store_refresh_token,
    verify_refresh_token,
    get_user_by_id
)
from app.dependencies import get_db
from app.logger import log

router = APIRouter(prefix="/auth", tags=["Authentication"])


@router.post("/register", status_code=status.HTTP_201_CREATED, response_model=dict)
def register(
    request: RegisterRequest,
    db: pymysql.Connection = Depends(get_db)
):
    """
    Register a new user account.
    
    Returns user profile without password.
    """
    try:
        # Validate password length (bcrypt 72-byte limit)
        password_bytes = len(request.password.encode('utf-8'))
        if password_bytes > 72:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Password is too long. Maximum 72 characters allowed."
            )
        
        user = create_user(
            db=db,
            name=request.name,
            email=request.email,
            password=request.password
        )
        return user
        
    except HTTPException:
        raise
    except ValueError as e:
        error_message = str(e)
        if "already registered" in error_message.lower() or "email" in error_message.lower():
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="This email is already registered. Please use a different email or try logging in instead."
            )
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=error_message
        )
    except Exception as e:
        log.error(f"Registration error: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Registration failed"
        )


@router.post("/login", response_model=AuthTokensResponse)
def login(
    request: LoginRequest,
    db: pymysql.Connection = Depends(get_db)
):
    """
    Authenticate user and return JWT tokens.
    """
    try:
        user = authenticate_user(db, request.email, request.password)
    except Exception as e:
        log.error(f"Login authentication error: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Authentication service error. Please try again."
        )
    
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid credentials"
        )
    
    try:
        # Create tokens
        access_token_expires = timedelta(minutes=30)
        access_token = create_access_token(
            data={"sub": str(user["id"])},
            expires_delta=access_token_expires
        )
        
        refresh_token, refresh_expires = create_refresh_token(
            data={"sub": str(user["id"])}
        )
        
        # Store refresh token
        store_refresh_token(db, user["id"], refresh_token, refresh_expires)
        
        return AuthTokensResponse(
            access_token=access_token,
            refresh_token=refresh_token,
            expires_at=datetime.utcnow() + access_token_expires
        )
    except Exception as e:
        log.error(f"Login token creation error: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to create authentication tokens. Please try again."
        )


@router.post("/refresh", response_model=AuthTokensResponse)
def refresh(
    request: RefreshTokenRequest,
    db: pymysql.Connection = Depends(get_db)
):
    """
    Refresh access token using refresh token.
    """
    user_id = verify_refresh_token(db, request.refresh_token)
    
    if not user_id:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired refresh token"
        )
    
    # Verify user exists
    user = get_user_by_id(db, user_id)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="User not found"
        )
    
    # Create new tokens
    access_token_expires = timedelta(minutes=30)
    access_token = create_access_token(
        data={"sub": str(user_id)},
        expires_delta=access_token_expires
    )
    
    refresh_token, refresh_expires = create_refresh_token(
        data={"sub": str(user_id)}
    )
    
    # Store new refresh token
    store_refresh_token(db, user_id, refresh_token, refresh_expires)
    
    return AuthTokensResponse(
        access_token=access_token,
        refresh_token=refresh_token,
        expires_at=datetime.utcnow() + access_token_expires
    )

