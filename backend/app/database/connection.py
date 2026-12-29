"""MySQL database connection"""
import pymysql
from contextlib import contextmanager
from typing import Generator

from app.config import get_settings
from app.logger import log

settings = get_settings()


@contextmanager
def get_db_connection() -> Generator[pymysql.Connection, None, None]:
    """
    Context manager for database connections.
    
    Yields:
        Database connection
        
    Usage:
        with get_db_connection() as conn:
            cursor = conn.cursor()
            cursor.execute("SELECT * FROM users")
    """
    conn = None
    try:
        conn = pymysql.connect(
            host=settings.database_host,
            port=settings.database_port,
            user=settings.database_user,
            password=settings.database_password,
            database=settings.database_name,
            charset='utf8mb4',
            cursorclass=pymysql.cursors.DictCursor,
            autocommit=False,
            connect_timeout=5,  # 5 second connection timeout
            read_timeout=10,    # 10 second read timeout
            write_timeout=10    # 10 second write timeout
        )
        log.debug("Database connection established")
        yield conn
        conn.commit()
    except Exception as e:
        if conn:
            conn.rollback()
        log.error(f"Database error: {str(e)}")
        raise
    finally:
        if conn:
            conn.close()
            log.debug("Database connection closed")


def test_connection() -> bool:
    """Test database connection"""
    try:
        with get_db_connection() as conn:
            conn.ping(reconnect=True)
            log.info("Database connection test successful")
            return True
    except Exception as e:
        log.error(f"Database connection test failed: {str(e)}")
        return False

