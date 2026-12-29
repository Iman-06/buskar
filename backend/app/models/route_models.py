"""Route and stop request/response models"""
from pydantic import BaseModel, Field
from typing import List, Optional


class TransitStopResponse(BaseModel):
    """Transit stop response"""
    id: str
    name: str
    lat: float
    lng: float
    sequence: int
    zone: Optional[str] = None
    frequency_text: Optional[str] = None
    route_codes: List[str] = []
    
    class Config:
        populate_by_name = True


class TimetableEntryResponse(BaseModel):
    """Timetable entry response"""
    day_type: str
    first_departure: str
    last_departure: str
    frequency_minutes: int


class TransitRouteResponse(BaseModel):
    """Transit route response"""
    id: str
    code: str
    name: str
    description: str
    system: str
    primary_color: str
    hero_image: str
    operating_hours: str
    frequency_minutes: int
    polyline_geojson: str
    stops: List[TransitStopResponse] = []
    timetables: List[TimetableEntryResponse] = []

