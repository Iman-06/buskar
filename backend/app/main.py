"""FastAPI application entry point"""
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.config import get_settings
from app.logger import setup_logger, log
from app.database.connection import test_connection
from app.controllers import auth_controller, user_controller, route_controller, planner_controller

settings = get_settings()

# Create FastAPI app
app = FastAPI(
    title="BusKar API",
    description="Backend API for BusKar transit planning application",
    version="1.0.0"
)

# CORS middleware
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # In production, specify actual frontend origins
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Include routers
app.include_router(auth_controller.router)
app.include_router(user_controller.router)
app.include_router(route_controller.router)
app.include_router(planner_controller.router)


@app.on_event("startup")
async def startup_event():
    """Run on application startup"""
    log.info("Starting BusKar API server...")
    
    # Test database connection
    if test_connection():
        log.info("Database connection successful")
    else:
        log.error("Database connection failed - check your configuration")


@app.get("/")
def root():
    """Root endpoint"""
    return {
        "message": "BusKar API",
        "version": "1.0.0",
        "docs": "/docs"
    }


@app.get("/health")
def health_check():
    """Health check endpoint"""
    db_ok = test_connection()
    return {
        "status": "healthy" if db_ok else "unhealthy",
        "database": "connected" if db_ok else "disconnected"
    }


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(
        "app.main:app",
        host=settings.api_host,
        port=settings.api_port,
        reload=settings.debug
    )

