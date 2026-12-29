"""Routes and stops API controllers"""
from fastapi import APIRouter, Depends, Query
from typing import List, Optional
import pymysql

from app.models.route_models import TransitRouteResponse, TransitStopResponse
from app.services.route_service import (
    get_all_routes,
    get_route_by_id,
    get_nearby_stops
)
from app.dependencies import get_db
from app.logger import log

router = APIRouter(tags=["Routes"])


@router.get("/routes", response_model=List[TransitRouteResponse])
def list_routes(
    system: Optional[str] = Query(None, description="Filter by system type"),
    db: pymysql.Connection = Depends(get_db)
):
    """Get list of all routes, optionally filtered by system"""
    routes = get_all_routes(db, system=system, include_stops=True, include_timetables=True)
    
    # Convert to response models
    result = []
    for route in routes:
        stops = [TransitStopResponse(**stop) for stop in route["stops"]]
        timetables = route["timetables"]
        
        result.append(TransitRouteResponse(
            id=route["id"],
            code=route["code"],
            name=route["name"],
            description=route["description"],
            system=route["system"],
            primary_color=route["primary_color"],
            hero_image=route["hero_image"],
            operating_hours=route["operating_hours"],
            frequency_minutes=route["frequency_minutes"],
            polyline_geojson=route["polyline_geojson"],
            stops=stops,
            timetables=timetables
        ))
    
    return result


@router.get("/routes/search", response_model=List[TransitRouteResponse])
def search_routes_by_code(
    query: str = Query(..., description="Route code or name to search for"),
    db: pymysql.Connection = Depends(get_db)
):
    """Search for routes by code or name (case-insensitive, partial match)"""
    cursor = db.cursor()
    
    try:
        # Search routes by code or name (case-insensitive, partial match)
        search_pattern = f"%{query}%"
        cursor.execute(
            """SELECT id FROM routes 
               WHERE LOWER(code) LIKE LOWER(%s) 
                  OR LOWER(name) LIKE LOWER(%s)
               ORDER BY `system`,
                        CASE 
                          WHEN code LIKE 'SP%%' THEN CAST(SUBSTRING(code, 3) AS UNSIGNED)
                          ELSE 999 
                        END, code""",
            (search_pattern, search_pattern)
        )
        route_ids = [row["id"] for row in cursor.fetchall()]
        cursor.close()
        
        if not route_ids:
            return []
        
        # Get full route details with stops and timetables
        routes = []
        for route_id in route_ids:
            try:
                route = get_route_by_id(db, route_id)
                if route:
                    stops = [TransitStopResponse(**stop) for stop in route.get("stops", [])]
                    timetables = route.get("timetables", [])
                    
                    routes.append(TransitRouteResponse(
                        id=route["id"],
                        code=route["code"],
                        name=route["name"],
                        description=route["description"],
                        system=route["system"],
                        primary_color=route["primary_color"],
                        hero_image=route["hero_image"],
                        operating_hours=route["operating_hours"],
                        frequency_minutes=route["frequency_minutes"],
                        polyline_geojson=route["polyline_geojson"],
                        stops=stops,
                        timetables=timetables
                    ))
            except Exception as route_error:
                # Log error but continue processing other routes
                log.warning(f"Error getting route {route_id}: {str(route_error)}")
                continue
        
        return routes
        
    except Exception as e:
        cursor.close()
        log.error(f"Error searching routes: {str(e)}")
        # Return empty list instead of raising exception
        return []


@router.get("/routes/{route_id}", response_model=TransitRouteResponse)
def get_route_detail(
    route_id: str,
    db: pymysql.Connection = Depends(get_db)
):
    """Get detailed information about a specific route"""
    route = get_route_by_id(db, route_id)
    
    if not route:
        from fastapi import HTTPException, status
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Route not found"
        )
    
    stops = [TransitStopResponse(**stop) for stop in route["stops"]]
    timetables = route["timetables"]
    
    return TransitRouteResponse(
        id=route["id"],
        code=route["code"],
        name=route["name"],
        description=route["description"],
        system=route["system"],
        primary_color=route["primary_color"],
        hero_image=route["hero_image"],
        operating_hours=route["operating_hours"],
        frequency_minutes=route["frequency_minutes"],
        polyline_geojson=route["polyline_geojson"],
        stops=stops,
        timetables=timetables
    )


@router.get("/stops/nearby", response_model=List[TransitStopResponse])
def get_nearby_stops_endpoint(
    lat: float = Query(..., description="Latitude"),
    lng: float = Query(..., description="Longitude"),
    radius_km: float = Query(1.5, description="Search radius in kilometers"),
    db: pymysql.Connection = Depends(get_db)
):
    """Find transit stops near a given location"""
    stops = get_nearby_stops(db, lat, lng, radius_km)
    return [TransitStopResponse(**stop) for stop in stops]