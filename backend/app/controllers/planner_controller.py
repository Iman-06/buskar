"""Journey planner API controllers"""
from fastapi import APIRouter, Depends, HTTPException, status
import pymysql

from app.models.planner_models import PlannerRequest, PlannerResponse, JourneyItinerary
from app.services.planner_service import plan_journey
from app.dependencies import get_db
from app.logger import log

router = APIRouter(tags=["Planner"])


@router.post("/planner", response_model=PlannerResponse)
def plan_journey_endpoint(
    request: PlannerRequest,
    db: pymysql.Connection = Depends(get_db)
):
    """
    Plan journey from origin to destination.
    
    Accepts stop IDs or coordinates for origin/destination.
    """
    try:
        # Convert request to dict format
        origin_dict = {}
        if request.origin.stop_id:
            origin_dict["stop_id"] = request.origin.stop_id
        elif request.origin.lat and request.origin.lng:
            origin_dict["lat"] = request.origin.lat
            origin_dict["lng"] = request.origin.lng
        else:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Origin must have stop_id or lat/lng"
            )
        
        dest_dict = {}
        if request.destination.stop_id:
            dest_dict["stop_id"] = request.destination.stop_id
        elif request.destination.lat and request.destination.lng:
            dest_dict["lat"] = request.destination.lat
            dest_dict["lng"] = request.destination.lng
        else:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Destination must have stop_id or lat/lng"
            )
        
        log.info(f"[Planner] Planning journey: origin={origin_dict}, destination={dest_dict}, time={request.time}")
        
        # Plan journey
        itineraries = plan_journey(
            db=db,
            origin=origin_dict,
            destination=dest_dict,
            preferred_time=request.time,
            prefer_arrival=request.prefer_arrival
        )
        
        log.info(f"[Planner] Found {len(itineraries)} itinerary options")
        
        # Convert to response models
        itinerary_models = [JourneyItinerary(**it) for it in itineraries]
        
        return PlannerResponse(itineraries=itinerary_models)
        
    except HTTPException:
        raise
    except Exception as e:
        log.error(f"Error in planner endpoint: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Failed to plan journey"
        )

