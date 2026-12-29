"""Routes and stops business logic"""
import pymysql
import json
from typing import List, Dict, Optional
import math

from app.logger import log


def calculate_distance(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    """Calculate distance between two coordinates in meters using Haversine formula"""
    R = 6371000  # Earth radius in meters
    
    phi1 = math.radians(lat1)
    phi2 = math.radians(lat2)
    delta_phi = math.radians(lat2 - lat1)
    delta_lambda = math.radians(lon2 - lon1)
    
    a = (math.sin(delta_phi / 2) ** 2 +
         math.cos(phi1) * math.cos(phi2) * math.sin(delta_lambda / 2) ** 2)
    c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))
    
    return R * c


def get_all_routes(
    db: pymysql.Connection,
    system: Optional[str] = None,
    include_stops: bool = False,
    include_timetables: bool = False
) -> List[Dict]:
    """Get all routes, optionally filtered by system"""
    cursor = db.cursor()
    
    try:
        if system:
            # Sort numerically for Speedo routes (SP01, SP02, etc.)
            # Extract number from code (e.g., SP01 -> 1, SP10 -> 10) for proper numeric sorting
            cursor.execute(
                """SELECT * FROM routes WHERE `system` = %s ORDER BY 
                   CASE 
                     WHEN code LIKE 'SP%%' THEN CAST(SUBSTRING(code, 3) AS UNSIGNED)
                     ELSE 999 
                   END, code""",
                (system,)
            )
        else:
            cursor.execute("""SELECT * FROM routes ORDER BY `system`, 
                          CASE 
                            WHEN code LIKE 'SP%%' THEN CAST(SUBSTRING(code, 3) AS UNSIGNED)
                            ELSE 999 
                          END, code""")
        
        routes = cursor.fetchall()
        result = []
        
        for route in routes:
            route_dict = {
                "id": route["id"],
                "code": route["code"],
                "name": route["name"],
                "description": route.get("description") or "",
                "system": route["system"],
                "primary_color": route["primary_color"],
                "hero_image": route.get("hero_image") or "",
                "operating_hours": route.get("operating_hours") or "06:00 - 22:00",
                "frequency_minutes": route["frequency_minutes"],
                "polyline_geojson": route.get("polyline_geojson") or "{}",
                "stops": [],
                "timetables": []
            }
            
            if include_stops:
                route_dict["stops"] = get_route_stops(db, route["id"])
            
            if include_timetables:
                route_dict["timetables"] = get_route_timetables(db, route["id"])
            
            result.append(route_dict)
        
        cursor.close()
        return result
        
    except Exception as e:
        cursor.close()
        log.error(f"Error getting routes: {str(e)}")
        raise


def get_route_by_id(
    db: pymysql.Connection,
    route_id: str
) -> Optional[Dict]:
    """Get route by ID or code with all stops and timetables"""
    cursor = db.cursor()
    
    try:
        # Try by ID first, then by code
        cursor.execute("SELECT * FROM routes WHERE id = %s OR code = %s", (route_id, route_id))
        route = cursor.fetchone()
        cursor.close()
        
        if not route:
            return None
        
        return {
            "id": route["id"],
            "code": route["code"],
            "name": route["name"],
            "description": route.get("description") or "",
            "system": route["system"],
            "primary_color": route["primary_color"],
            "hero_image": route.get("hero_image") or "",
            "operating_hours": route.get("operating_hours") or "06:00 - 22:00",
            "frequency_minutes": route["frequency_minutes"],
            "polyline_geojson": route.get("polyline_geojson") or "{}",
            "stops": get_route_stops(db, route["id"]),
            "timetables": get_route_timetables(db, route["id"])
        }
        
    except Exception as e:
        cursor.close()
        log.error(f"Error getting route: {str(e)}")
        raise


def get_route_stops(db: pymysql.Connection, route_id: str) -> List[Dict]:
    """Get stops for a route"""
    cursor = db.cursor()
    
    try:
        cursor.execute("""
            SELECT s.id, s.name, s.latitude, s.longitude, s.zone,
                   rs.sequence, rs.frequency_text
            FROM route_stops rs
            JOIN stops s ON rs.stop_id = s.id
            WHERE rs.route_id = %s
            ORDER BY rs.sequence
        """, (route_id,))
        
        stops = []
        for row in cursor.fetchall():
            stops.append({
                "id": row["id"],
                "name": row["name"],
                "lat": float(row["latitude"]),
                "lng": float(row["longitude"]),
                "sequence": row["sequence"],
                "zone": row.get("zone"),
                "frequency_text": row.get("frequency_text")
            })
        
        cursor.close()
        return stops
        
    except Exception as e:
        cursor.close()
        log.error(f"Error getting route stops: {str(e)}")
        raise


def get_route_timetables(db: pymysql.Connection, route_id: str) -> List[Dict]:
    """Get timetables for a route"""
    cursor = db.cursor()
    
    try:
        cursor.execute("""
            SELECT day_type, first_departure, last_departure, frequency_minutes
            FROM timetables
            WHERE route_id = %s
            ORDER BY day_type
        """, (route_id,))
        
        timetables = []
        for row in cursor.fetchall():
            timetables.append({
                "day_type": row["day_type"],
                "first_departure": str(row["first_departure"]),
                "last_departure": str(row["last_departure"]),
                "frequency_minutes": row["frequency_minutes"]
            })
        
        cursor.close()
        return timetables
        
    except Exception as e:
        cursor.close()
        log.error(f"Error getting route timetables: {str(e)}")
        raise


def get_nearby_stops(
    db: pymysql.Connection,
    latitude: float,
    longitude: float,
    radius_km: float = 1.5
) -> List[Dict]:
    """Get stops within radius of given coordinates"""
    cursor = db.cursor()
    
    try:
        # Get all stops and calculate distance
        cursor.execute("SELECT id, name, latitude, longitude, zone FROM stops")
        all_stops = cursor.fetchall()
        
        nearby_stops = []
        radius_meters = radius_km * 1000
        
        log.info(f"[get_nearby_stops] Searching for stops near lat={latitude}, lng={longitude}, radius={radius_km}km")
        
        for stop in all_stops:
            stop_lat = float(stop["latitude"])
            stop_lng = float(stop["longitude"])
            
            # Validate coordinates are in reasonable ranges (Lahore, Pakistan area)
            # Latitude should be between 30-32, Longitude between 73-75 for Lahore
            # If coordinates seem swapped (lat > 73 or lng < 30), try swapping
            if stop_lat > 73 or stop_lng < 30:
                # Likely swapped coordinates - try the other way
                log.warning(f"[get_nearby_stops] Potential coordinate swap detected for stop {stop['name']}: "
                          f"lat={stop_lat}, lng={stop_lng}. Trying swapped values.")
                # Try with swapped coordinates
                temp_lat = stop_lng
                temp_lng = stop_lat
                if 30 <= temp_lat <= 32 and 73 <= temp_lng <= 75:
                    log.info(f"[get_nearby_stops] Using swapped coordinates for {stop['name']}: "
                           f"lat={temp_lat}, lng={temp_lng}")
                    stop_lat = temp_lat
                    stop_lng = temp_lng
            
            # Debug: Log first few stops to check coordinates
            distance = calculate_distance(
                latitude, longitude,
                stop_lat, stop_lng
            )
            
            # Log problematic coordinates (distance > 100km)
            if distance > 100000:
                log.warning(f"[get_nearby_stops] Large distance detected: {distance/1000:.2f}km to stop {stop['name']} "
                          f"(lat={stop_lat}, lng={stop_lng}) from origin (lat={latitude}, lng={longitude})")
            
            if distance <= radius_meters:
                # Get all routes that pass through this stop
                cursor2 = db.cursor()
                cursor2.execute("""
                    SELECT r.code, r.system, rs.frequency_text, rs.sequence
                    FROM route_stops rs
                    JOIN routes r ON rs.route_id = r.id
                    WHERE rs.stop_id = %s
                    ORDER BY r.system, r.code
                """, (stop["id"],))
                route_rows = cursor2.fetchall()
                cursor2.close()
                
                # Get route codes
                route_codes = [row["code"] for row in route_rows]
                systems = list(set([row["system"] for row in route_rows]))
                
                # Get frequency_text and sequence from first route
                freq_text = route_rows[0].get("frequency_text") if route_rows else None
                sequence = route_rows[0].get("sequence") if route_rows else 0
                
                # Determine primary system (prefer orangeLine > metro > feeder)
                primary_system = None
                if 'orangeLine' in systems:
                    primary_system = 'orangeLine'
                elif 'metro' in systems:
                    primary_system = 'metro'
                elif 'feeder' in systems:
                    primary_system = 'feeder'
                
                nearby_stops.append({
                    "id": stop["id"],
                    "name": stop["name"],
                    "lat": float(stop["latitude"]),
                    "lng": float(stop["longitude"]),
                    "sequence": sequence,
                    "zone": primary_system or stop.get("zone"),
                    "frequency_text": freq_text,
                    "route_codes": route_codes,  # List of route codes
                    "_distance": distance  # For sorting
                })
        
        # Sort by distance
        nearby_stops.sort(key=lambda x: x["_distance"])
        
        log.info(f"[get_nearby_stops] Found {len(nearby_stops)} stops within {radius_km}km radius")
        
        # Remove distance key and limit to top 30
        result = []
        for stop in nearby_stops[:30]:
            stop_dict = {k: v for k, v in stop.items() if k != "_distance"}
            # Log returned stops for debugging
            log.debug(f"[get_nearby_stops] Returning stop: {stop_dict['name']} at lat={stop_dict['lat']}, lng={stop_dict['lng']}")
            result.append(stop_dict)
        
        cursor.close()
        return result
        
    except Exception as e:
        cursor.close()
        log.error(f"Error getting nearby stops: {str(e)}")
        raise

