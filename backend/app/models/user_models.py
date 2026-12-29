"""User profile request/response models"""
from pydantic import BaseModel, Field
from typing import List, Optional


class UserProfileResponse(BaseModel):
    """User profile response"""
    id: int
    name: str
    email: str
    avatar_url: Optional[str] = None
    favorites: List[str] = []
    
    class Config:
        json_schema_extra = {
            "example": {
                "id": 1,
                "name": "John Doe",
                "email": "john@example.com",
                "avatar_url": None,
                "favorites": ["FRT03", "MET01"]
            }
        }


class UpdateProfileRequest(BaseModel):
    """Update user profile request"""
    name: Optional[str] = Field(None, min_length=1, max_length=255)
    favorites: Optional[List[str]] = None

