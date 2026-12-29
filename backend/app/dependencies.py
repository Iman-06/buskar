"""Dependency injection functions - centralized in single file"""
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from jose import JWTError, jwt
from typing import Optional

from app.config import get_settings
from app.database.connection import get_db_connection
from app.logger import log
import pymysql

settings = get_settings()
security = HTTPBearer()


def get_db():
    """Dependency to get database connection"""
    with get_db_connection() as conn:
        yield conn


def get_current_user_id(
    credentials: HTTPAuthorizationCredentials = Depends(security)
) -> int:
    """
    Dependency to get current authenticated user ID from JWT token.
    
    Args:
        credentials: Bearer token from Authorization header
        
    Returns:
        User ID
        
    Raises:
        HTTPException: If token is invalid or expired
    """
    token = credentials.credentials
    
    try:
        payload = jwt.decode(
            token,
            settings.jwt_secret_key,
            algorithms=[settings.jwt_algorithm]
        )
        user_id = payload.get("sub")
        
        if user_id is None or payload.get("type") != "access":
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid authentication credentials"
            )
        
        return int(user_id)
        
    except JWTError as e:
        log.warning(f"JWT decode error: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid authentication credentials"
        )


def get_current_user(
    db: pymysql.Connection = Depends(get_db),
    user_id: int = Depends(get_current_user_id)
):
    """
    Dependency to get current authenticated user from database.
    
    Returns:
        Dict with user data
    """
    cursor = db.cursor()
    cursor.execute(
        "SELECT id, name, email, avatar_url FROM users WHERE id = %s",
        (user_id,)
    )
    user = cursor.fetchone()
    cursor.close()
    
    if not user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User not found"
        )
    
    return user

