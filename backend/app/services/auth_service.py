"""Authentication business logic"""
from datetime import datetime, timedelta
from jose import jwt
import bcrypt
import pymysql
from typing import Dict, Optional, Tuple

from app.config import get_settings
from app.logger import log

settings = get_settings()


def hash_password(password: str) -> str:
    """Hash a password using bcrypt (supports max 72 bytes)"""
    # Bcrypt has a 72-byte limit, truncate if necessary
    password_bytes = password.encode('utf-8')
    if len(password_bytes) > 72:
        password_bytes = password_bytes[:72]
    # Use bcrypt directly to avoid passlib issues
    salt = bcrypt.gensalt()
    hashed = bcrypt.hashpw(password_bytes, salt)
    return hashed.decode('utf-8')


def verify_password(plain_password: str, hashed_password: str) -> bool:
    """Verify a password against a hash using bcrypt (supports max 72 bytes)"""
    # Bcrypt has a 72-byte limit, truncate if necessary
    password_bytes = plain_password.encode('utf-8')
    if len(password_bytes) > 72:
        password_bytes = password_bytes[:72]
    # Use bcrypt directly to avoid passlib issues
    try:
        return bcrypt.checkpw(password_bytes, hashed_password.encode('utf-8'))
    except Exception:
        return False


def create_access_token(data: Dict, expires_delta: Optional[timedelta] = None) -> str:
    """Create a JWT access token"""
    to_encode = data.copy()
    
    if expires_delta:
        expire = datetime.utcnow() + expires_delta
    else:
        expire = datetime.utcnow() + timedelta(minutes=settings.access_token_expire_minutes)
    
    to_encode.update({"exp": expire, "type": "access"})
    encoded_jwt = jwt.encode(to_encode, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)
    return encoded_jwt


def create_refresh_token(data: Dict) -> Tuple[str, datetime]:
    """Create a JWT refresh token and return token with expiration"""
    to_encode = data.copy()
    expire = datetime.utcnow() + timedelta(days=settings.refresh_token_expire_days)
    
    to_encode.update({"exp": expire, "type": "refresh"})
    encoded_jwt = jwt.encode(to_encode, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)
    return encoded_jwt, expire


def decode_token(token: str) -> Dict:
    """Decode a JWT token"""
    return jwt.decode(token, settings.jwt_secret_key, algorithms=[settings.jwt_algorithm])


def create_user(
    db: pymysql.Connection,
    name: str,
    email: str,
    password: str
) -> Dict:
    """
    Create a new user in the database.
    
    Returns:
        Dict with user data (without password)
    """
    cursor = db.cursor()
    
    try:
        # Check if email already exists
        cursor.execute("SELECT id FROM users WHERE email = %s", (email,))
        if cursor.fetchone():
            cursor.close()
            raise ValueError("Email already registered")
        
        # Hash password and insert user
        password_hash = hash_password(password)
        cursor.execute(
            "INSERT INTO users (name, email, password_hash) VALUES (%s, %s, %s)",
            (name, email, password_hash)
        )
        
        user_id = cursor.lastrowid
        cursor.close()
        
        log.info(f"User created: {email} (ID: {user_id})")
        
        return {
            "id": user_id,
            "name": name,
            "email": email,
            "avatar_url": None,
            "favorites": []
        }
        
    except Exception as e:
        cursor.close()
        log.error(f"Error creating user: {str(e)}")
        raise


def authenticate_user(
    db: pymysql.Connection,
    email: str,
    password: str
) -> Optional[Dict]:
    """
    Authenticate a user with email and password.
    
    Returns:
        User dict if authentication successful, None otherwise
    """
    cursor = db.cursor()
    
    try:
        cursor.execute(
            "SELECT id, name, email, password_hash, avatar_url FROM users WHERE email = %s",
            (email,)
        )
        user = cursor.fetchone()
        cursor.close()
        
        if not user:
            return None
        
        if not verify_password(password, user["password_hash"]):
            return None
        
        # Get user favorites
        cursor = db.cursor()
        cursor.execute(
            "SELECT route_id FROM user_favorites WHERE user_id = %s",
            (user["id"],)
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
        log.error(f"Error authenticating user: {str(e)}")
        raise


def get_user_by_id(db: pymysql.Connection, user_id: int) -> Optional[Dict]:
    """Get user by ID"""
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
            "SELECT route_id FROM user_favorites WHERE user_id = %s",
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
        log.error(f"Error getting user: {str(e)}")
        raise


def store_refresh_token(
    db: pymysql.Connection,
    user_id: int,
    token: str,
    expires_at: datetime
) -> None:
    """Store refresh token in database"""
    cursor = db.cursor()
    
    try:
        # Delete old tokens for this user
        cursor.execute(
            "DELETE FROM refresh_tokens WHERE user_id = %s OR expires_at < NOW()",
            (user_id,)
        )
        
        # Insert new token
        cursor.execute(
            "INSERT INTO refresh_tokens (user_id, token, expires_at) VALUES (%s, %s, %s)",
            (user_id, token, expires_at)
        )
        cursor.close()
        
    except Exception as e:
        cursor.close()
        log.error(f"Error storing refresh token: {str(e)}")
        raise


def verify_refresh_token(db: pymysql.Connection, token: str) -> Optional[int]:
    """
    Verify refresh token and return user ID if valid.
    
    Returns:
        User ID if token is valid, None otherwise
    """
    try:
        payload = decode_token(token)
        
        if payload.get("type") != "refresh":
            return None
        
        user_id = int(payload.get("sub"))
        
        # Check if token exists in database
        cursor = db.cursor()
        cursor.execute(
            "SELECT user_id FROM refresh_tokens WHERE token = %s AND expires_at > NOW()",
            (token,)
        )
        result = cursor.fetchone()
        cursor.close()
        
        if not result:
            return None
        
        return user_id
        
    except Exception as e:
        log.warning(f"Error verifying refresh token: {str(e)}")
        return None

