"""Main entry point for running the server"""
from app.main import app
from app.config import get_settings
import uvicorn

settings = get_settings()

if __name__ == "__main__":
    uvicorn.run(
        "app.main:app",
        host=settings.api_host,
        port=settings.api_port,
        reload=settings.debug
    )

