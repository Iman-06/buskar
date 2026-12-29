"""Create the BusKar database, its tables and the transit data.

Usage (from the backend folder):
    python scripts/setup_database.py              # schema + routes, stops, timetables
    python scripts/setup_database.py --demo-user  # also create test@example.com / password123
"""
import argparse
import sys
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(BACKEND_DIR))

import pymysql
from pymysql.constants import CLIENT

from app.config import get_settings
from app.services.auth_service import create_user

DEMO_USER = {"name": "Test User", "email": "test@example.com", "password": "password123"}


def run_sql_file(conn: pymysql.Connection, filename: str) -> None:
    sql = (BACKEND_DIR / "database" / filename).read_text(encoding="utf-8")
    with conn.cursor() as cursor:
        cursor.execute(sql)
        while cursor.nextset():
            pass
    print(f"Applied {filename}")


def main() -> None:
    parser = argparse.ArgumentParser(description="Set up the BusKar MySQL database")
    parser.add_argument("--demo-user", action="store_true", help="also create a demo login")
    args = parser.parse_args()

    settings = get_settings()
    conn = pymysql.connect(
        host=settings.database_host,
        port=settings.database_port,
        user=settings.database_user,
        password=settings.database_password,
        charset="utf8mb4",
        client_flag=CLIENT.MULTI_STATEMENTS,
        cursorclass=pymysql.cursors.DictCursor,
    )
    try:
        with conn.cursor() as cursor:
            cursor.execute(
                f"CREATE DATABASE IF NOT EXISTS `{settings.database_name}` "
                "CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci"
            )
        conn.select_db(settings.database_name)
        run_sql_file(conn, "schema.sql")
        run_sql_file(conn, "seed.sql")

        if args.demo_user:
            try:
                create_user(conn, **DEMO_USER)
                print(f"Created demo user {DEMO_USER['email']}")
            except ValueError:
                print(f"Demo user {DEMO_USER['email']} already exists")
        conn.commit()
    finally:
        conn.close()

    print(f"Database '{settings.database_name}' is ready")


if __name__ == "__main__":
    main()
