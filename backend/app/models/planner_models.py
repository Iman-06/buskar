"""Journey planner request/response models"""
from pydantic import BaseModel, Field
from typing import List, Optional
from datetime import datetime


class LocationPoint(BaseModel):
    """Location point (stop ID or coordinates)"""
    stop_id: Optional[str] = None
    lat: Optional[float] = Field(None, ge=-90, le=90)
    lng: Optional[float] = Field(None, ge=-180, le=180)


class PlannerRequest(BaseModel):
    """Journey planner request"""
    origin: LocationPoint
    destination: LocationPoint
    time: datetime
    prefer_arrival: bool = False


class JourneySegment(BaseModel):
    """Journey segment (walk, ride, or transfer)"""
    type: str  # "walk", "ride", or "transfer"
    title: str
    description: str
    start_time: str
    end_time: str
    duration_minutes: int
    distance_meters: Optional[int] = None
    route_code: Optional[str] = None
    board_stop: Optional[str] = None
    alight_stop: Optional[str] = None


class JourneyItinerary(BaseModel):
    """Journey itinerary response"""
    id: str
    total_duration_minutes: int
    walking_minutes: int
    transit_minutes: int
    transfers: int
    segments: List[JourneySegment]


class PlannerResponse(BaseModel):
    """Journey planner response"""
    itineraries: List[JourneyItinerary] = []

