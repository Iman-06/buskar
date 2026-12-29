"""User profile business logic"""
import pymysql
from typing import Dict, Optional, List

from app.logger import log


def get_user_profile(db: pymysql.Connection, user_id: int) -> Optional[Dict]:
    """Get user profile with favorites"""
    cursor = db.cursor()
    
    try:
        cursor.execute(
            "SELECT id, name, email, avatar_url FROM users WHERE id = %s",
            (user_id,)
        )
        user = cursor.fetchone()
        cursor.close()
        
        if not user:
            return None
        
        # Get favorites
        cursor = db.cursor()
        cursor.execute(
            "SELECT route_id FROM user_favorites WHERE user_id = %s ORDER BY created_at",
            (user_id,)
        )
        favorites = [row["route_id"] for row in cursor.fetchall()]
        cursor.close()
        
        return {
            "id": user["id"],
            "name": user["name"],
            "email": user["email"],
            "avatar_url": user.get("avatar_url"),
            "favorites": favorites
        }
        
    except Exception as e:
        cursor.close()
        log.error(f"Error getting user profile: {str(e)}")
        raise


def update_user_profile(
    db: pymysql.Connection,
    user_id: int,
    name: Optional[str] = None,
    favorites: Optional[List[str]] = None
) -> Dict:
    """Update user profile"""
    cursor = db.cursor()
    
    try:
        updates = []
        params = []
        
        if name is not None:
            updates.append("name = %s")
            params.append(name)
        
        if updates:
            params.append(user_id)
            cursor.execute(
                f"UPDATE users SET {', '.join(updates)} WHERE id = %s",
                tuple(params)
            )
        
        # Update favorites if provided
        if favorites is not None:
            # Delete existing favorites
            cursor.execute("DELETE FROM user_favorites WHERE user_id = %s", (user_id,))
            
            # Insert new favorites
            for route_id in favorites:
                cursor.execute(
                    "INSERT INTO user_favorites (user_id, route_id) VALUES (%s, %s)",
                    (user_id, route_id)
                )
        
        cursor.close()
        
        # Return updated profile
        return get_user_profile(db, user_id)
        
    except Exception as e:
        cursor.close()
        log.error(f"Error updating user profile: {str(e)}")
        raise

