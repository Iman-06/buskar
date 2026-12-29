"""User profile API controllers"""
from fastapi import APIRouter, Depends, HTTPException, status
import pymysql

from app.models.user_models import UserProfileResponse, UpdateProfileRequest
from app.services.user_service import get_user_profile, update_user_profile
from app.dependencies import get_db, get_current_user_id
from app.logger import log

router = APIRouter(prefix="/user", tags=["User"])


@router.get("/me", response_model=UserProfileResponse)
def get_my_profile(
    user_id: int = Depends(get_current_user_id),
    db: pymysql.Connection = Depends(get_db)
):
    """Get current authenticated user's profile"""
    user = get_user_profile(db, user_id)
    
    if not user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="User not found"
        )
    
    return UserProfileResponse(**user)


@router.put("/me", response_model=UserProfileResponse)
def update_my_profile(
    request: UpdateProfileRequest,
    user_id: int = Depends(get_current_user_id),
    db: pymysql.Connection = Depends(get_db)
):
    """Update current user's profile"""
    try:
        updated_user = update_user_profile(
            db=db,
            user_id=user_id,
            name=request.name,
            favorites=request.favorites
        )
        
        if not updated_user:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="User not found"
            )
        
        return UserProfileResponse(**updated_user)
        
    except Exception as e:
        log.error(f"Error updating profile: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to update profile"
        )

