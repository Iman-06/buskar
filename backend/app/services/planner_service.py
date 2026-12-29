"""Journey planner business logic with routing algorithm"""
import pymysql
from typing import List, Dict, Optional, Tuple
from datetime import datetime, timedelta
import uuid

from app.logger import log
from app.services.route_service import calculate_distance, get_route_by_id, get_nearby_stops


def find_stop_by_id(db: pymysql.Connection, stop_id: str) -> Optional[Dict]:
    """Find stop by ID"""
    cursor = db.cursor()
    try:
        cursor.execute(
            "SELECT id, name, latitude, longitude FROM stops WHERE id = %s",
            (stop_id,)
        )
        stop = cursor.fetchone()
        cursor.close()
        
        if stop:
            return {
                "id": stop["id"],
                "name": stop["name"],
                "latitude": float(stop["latitude"]),
                "longitude": float(stop["longitude"])
            }
        return None
    except Exception as e:
        cursor.close()
        log.error(f"Error finding stop: {str(e)}")
        return None


def find_stop_by_name(db: pymysql.Connection, stop_name: str) -> Optional[Dict]:
    """Find stop by name (case-insensitive, partial match)"""
    cursor = db.cursor()
    try:
        # Try exact match first
        cursor.execute(
            "SELECT id, name, latitude, longitude FROM stops WHERE LOWER(name) = LOWER(%s) LIMIT 1",
            (stop_name,)
        )
        stop = cursor.fetchone()
        
        if not stop:
            # Try partial match
            cursor.execute(
                "SELECT id, name, latitude, longitude FROM stops WHERE LOWER(name) LIKE LOWER(%s) LIMIT 1",
                (f"%{stop_name}%",)
            )
            stop = cursor.fetchone()
        
        cursor.close()
        
        if stop:
            return {
                "id": stop["id"],
                "name": stop["name"],
                "latitude": float(stop["latitude"]),
                "longitude": float(stop["longitude"])
            }
        return None
    except Exception as e:
        cursor.close()
        log.error(f"Error finding stop by name: {str(e)}")
        return None


def find_nearest_stop(
    db: pymysql.Connection,
    latitude: float,
    longitude: float,
    max_distance_meters: float = 1000
) -> Optional[Dict]:
    """Find nearest stop to given coordinates"""
    stops = get_nearby_stops(db, latitude, longitude, radius_km=max_distance_meters / 1000)
    
    if not stops:
        return None
    
    # Find closest
    min_distance = float('inf')
    closest = None
    
    for stop in stops:
        distance = calculate_distance(
            latitude, longitude,
            stop["lat"], stop["lng"]
        )
        if distance < min_distance:
            min_distance = distance
            closest = stop
    
    if closest:
        return {
            "id": closest["id"],
            "name": closest["name"],
            "latitude": closest["lat"],
            "longitude": closest["lng"]
        }
    
    return None


def get_stop_routes(db: pymysql.Connection, stop_id: str) -> List[Dict]:
    """Get all routes that pass through a stop"""
    cursor = db.cursor()
    
    try:
        cursor.execute("""
            SELECT r.*, rs.sequence
            FROM routes r
            JOIN route_stops rs ON r.id = rs.route_id
            WHERE rs.stop_id = %s
            ORDER BY r.`system`, r.code
        """, (stop_id,))
        
        routes = []
        for row in cursor.fetchall():
            routes.append({
                "id": row["id"],
                "code": row["code"],
                "name": row["name"],
                "system": row["system"],
                "sequence": row["sequence"]
            })
        
        cursor.close()
        return routes
        
    except Exception as e:
        cursor.close()
        log.error(f"Error getting stop routes: {str(e)}")
        return []


def can_reach_via_route(
    db: pymysql.Connection,
    route_id: str,
    from_stop_id: str,
    to_stop_id: str
) -> Optional[Dict]:
    """
    Check if we can reach to_stop from from_stop via route.
    Returns route info with sequence numbers if possible, None otherwise.
    """
    cursor = db.cursor()
    
    try:
        # Get sequences for both stops on this route
        cursor.execute("""
            SELECT stop_id, sequence
            FROM route_stops
            WHERE route_id = %s AND (stop_id = %s OR stop_id = %s)
        """, (route_id, from_stop_id, to_stop_id))
        
        stops_data = {}
        for row in cursor.fetchall():
            stops_data[row["stop_id"]] = row["sequence"]
        
        cursor.close()
        
        if from_stop_id not in stops_data or to_stop_id not in stops_data:
            return None
        
        from_seq = stops_data[from_stop_id]
        to_seq = stops_data[to_stop_id]
        
        # Allow bidirectional travel (trains/buses can go both directions)
        # For metro/rail systems, trains run in both directions
        # For bus routes, we'll also allow it as buses may have return routes
        
        if to_seq != from_seq:  # Not the same stop
            # Get route details
            route = get_route_by_id(db, route_id)
            if not route:
                return None
            
            # Get stop names
            from_stop = next((s for s in route["stops"] if s["id"] == from_stop_id), None)
            to_stop = next((s for s in route["stops"] if s["id"] == to_stop_id), None)
            
            if not from_stop or not to_stop:
                return None
            
            # Determine direction
            is_forward = to_seq > from_seq
            
            return {
                "route_id": route_id,
                "route_code": route["code"],
                "from_stop": from_stop["name"],
                "from_seq": from_seq,
                "to_stop": to_stop["name"],
                "to_seq": to_seq,
                "frequency_minutes": route["frequency_minutes"],
                "is_forward": is_forward
            }
        
        return None
        
    except Exception as e:
        cursor.close()
        log.error(f"Error checking route reachability: {str(e)}")
        return None


def calculate_walking_time(distance_meters: float) -> int:
    """Calculate walking time in minutes (assuming 5 km/h walking speed)"""
    # 5 km/h = 83.33 m/min
    minutes = int(distance_meters / 83.33)
    return max(1, minutes)  # At least 1 minute


def plan_journey(
    db: pymysql.Connection,
    origin: Dict,
    destination: Dict,
    preferred_time: datetime,
    prefer_arrival: bool = False
) -> List[Dict]:
    """
    Plan journey from origin to destination.
    
    Args:
        origin: Dict with stop_id or lat/lng
        destination: Dict with stop_id or lat/lng
        preferred_time: Preferred departure or arrival time
        prefer_arrival: True if preferred_time is arrival time
        
    Returns:
        List of itinerary dicts
    """
    try:
        # Resolve origin stop - try multiple methods
        origin_stop = None
        if origin.get("stop_id"):
            # Try ID first
            origin_stop = find_stop_by_id(db, origin["stop_id"])
            # If not found by ID, try as name (in case stop_id is actually a name)
            if not origin_stop:
                origin_stop = find_stop_by_name(db, origin["stop_id"])
        elif origin.get("stop_name"):
            origin_stop = find_stop_by_name(db, origin["stop_name"])
        elif origin.get("lat") and origin.get("lng"):
            origin_stop = find_nearest_stop(
                db,
                origin["lat"],
                origin["lng"]
            )
        
        if not origin_stop:
            log.warning(f"Could not find origin stop: {origin}")
            # Try to find by partial name match in all stops
            if origin.get("stop_id"):
                cursor = db.cursor()
                cursor.execute(
                    "SELECT id, name, latitude, longitude FROM stops WHERE LOWER(name) LIKE LOWER(%s) LIMIT 5",
                    (f"%{origin.get('stop_id')}%",)
                )
                matches = cursor.fetchall()
                cursor.close()
                if matches:
                    log.info(f"Found potential origin matches: {[m['name'] for m in matches]}")
                    # Use the first match
                    match = matches[0]
                    origin_stop = {
                        "id": match["id"],
                        "name": match["name"],
                        "latitude": float(match["latitude"]),
                        "longitude": float(match["longitude"])
                    }
                    log.info(f"Using matched origin stop: {origin_stop['name']} (ID: {origin_stop['id']})")
        
        if not origin_stop:
            log.error(f"Could not resolve origin stop after all attempts: {origin}")
            return []
        
        log.info(f"Found origin stop: {origin_stop['name']} (ID: {origin_stop['id']})")
        
        # Resolve destination stop - try multiple methods
        dest_stop = None
        if destination.get("stop_id"):
            # Try ID first
            dest_stop = find_stop_by_id(db, destination["stop_id"])
            # If not found by ID, try as name (in case stop_id is actually a name)
            if not dest_stop:
                dest_stop = find_stop_by_name(db, destination["stop_id"])
        elif destination.get("stop_name"):
            dest_stop = find_stop_by_name(db, destination["stop_name"])
        elif destination.get("lat") and destination.get("lng"):
            dest_stop = find_nearest_stop(
                db,
                destination["lat"],
                destination["lng"]
            )
        
        if not dest_stop:
            log.warning(f"Could not find destination stop: {destination}")
            # Try to find by partial name match in all stops
            if destination.get("stop_id"):
                cursor = db.cursor()
                cursor.execute(
                    "SELECT id, name, latitude, longitude FROM stops WHERE LOWER(name) LIKE LOWER(%s) LIMIT 5",
                    (f"%{destination.get('stop_id')}%",)
                )
                matches = cursor.fetchall()
                cursor.close()
                if matches:
                    log.info(f"Found potential destination matches: {[m['name'] for m in matches]}")
                    # Use the first match
                    match = matches[0]
                    dest_stop = {
                        "id": match["id"],
                        "name": match["name"],
                        "latitude": float(match["latitude"]),
                        "longitude": float(match["longitude"])
                    }
                    log.info(f"Using matched destination stop: {dest_stop['name']} (ID: {dest_stop['id']})")
        
        if not dest_stop:
            log.error(f"Could not resolve destination stop after all attempts: {destination}")
            return []
        
        log.info(f"Found destination stop: {dest_stop['name']} (ID: {dest_stop['id']})")
        
        # If same stop, return walking only
        if origin_stop["id"] == dest_stop["id"]:
            distance = calculate_distance(
                origin_stop["latitude"], origin_stop["longitude"],
                dest_stop["latitude"], dest_stop["longitude"]
            )
            walk_time = calculate_walking_time(distance)
            
            return [{
                "id": str(uuid.uuid4()),
                "total_duration_minutes": walk_time,
                "walking_minutes": walk_time,
                "transit_minutes": 0,
                "transfers": 0,
                "segments": [{
                    "type": "walk",
                    "title": f"Walk to {dest_stop['name']}",
                    "description": "Direct walk to destination",
                    "start_time": preferred_time.strftime("%H:%M"),
                    "end_time": (preferred_time + timedelta(minutes=walk_time)).strftime("%H:%M"),
                    "duration_minutes": walk_time,
                    "distance_meters": int(distance)
                }]
            }]
        
        # Find routes from origin stop
        origin_routes = get_stop_routes(db, origin_stop["id"])
        dest_routes = get_stop_routes(db, dest_stop["id"])
        
        log.info(f"Origin stop '{origin_stop['name']}' (ID: {origin_stop['id']}) is on {len(origin_routes)} routes: {[r['code'] for r in origin_routes]}")
        log.info(f"Destination stop '{dest_stop['name']}' (ID: {dest_stop['id']}) is on {len(dest_routes)} routes: {[r['code'] for r in dest_routes]}")
        
        # Check for direct route
        direct_route = None
        for route in origin_routes:
            if route["id"] in [r["id"] for r in dest_routes]:
                route_info = can_reach_via_route(
                    db,
                    route["id"],
                    origin_stop["id"],
                    dest_stop["id"]
                )
                if route_info:
                    direct_route = route_info
                    log.info(f"Found direct route: {route_info['route_code']} from '{route_info['from_stop']}' to '{route_info['to_stop']}'")
                    break
        
        # If no direct route found via get_stop_routes, do a cross-check
        if not direct_route:
            log.warning(f"No direct route found via get_stop_routes. Checking if any route has both stops...")
            cursor = db.cursor()
            try:
                cursor.execute("""
                    SELECT DISTINCT r.id, r.code, r.name
                    FROM routes r
                    JOIN route_stops rs1 ON r.id = rs1.route_id AND rs1.stop_id = %s
                    JOIN route_stops rs2 ON r.id = rs2.route_id AND rs2.stop_id = %s
                    WHERE rs1.route_id = rs2.route_id
                """, (origin_stop["id"], dest_stop["id"]))
                matching_routes = cursor.fetchall()
                
                if matching_routes:
                    log.info(f"Found {len(matching_routes)} routes with both stops via cross-check: {[r['code'] for r in matching_routes]}")
                    # Try to get route info for each matching route
                    for route_row in matching_routes:
                        route_info = can_reach_via_route(
                            db,
                            route_row["id"],
                            origin_stop["id"],
                            dest_stop["id"]
                        )
                        if route_info:
                            direct_route = route_info
                            log.info(f"Found direct route via cross-check: {route_info['route_code']} from '{route_info['from_stop']}' to '{route_info['to_stop']}'")
                            break
                else:
                    log.warning(f"No routes found with both stops '{origin_stop['name']}' and '{dest_stop['name']}'")
            except Exception as e:
                log.error(f"Error in cross-check query: {str(e)}")
            finally:
                cursor.close()
        
        itineraries = []
        
        # Direct route itinerary with intermediate stops
        if direct_route:
            route = get_route_by_id(db, direct_route["route_id"])
            if route:
                # Get all intermediate stops in sequence order
                intermediate_stops = []
                is_forward = direct_route.get("is_forward", True)
                from_seq = direct_route["from_seq"]
                to_seq = direct_route["to_seq"]
                
                for stop in sorted(route["stops"], key=lambda s: s.get("sequence", 0)):
                    stop_seq = stop.get("sequence", 0)
                    if is_forward:
                        if from_seq < stop_seq < to_seq:
                            intermediate_stops.append(stop["name"])
                    else:
                        # Reverse direction
                        if to_seq < stop_seq < from_seq:
                            intermediate_stops.append(stop["name"])
                
                # Calculate transit time (estimate based on stops)
                # Use absolute difference to handle both forward and reverse travel
                stop_count = abs(direct_route["to_seq"] - direct_route["from_seq"])
                transit_minutes = max(5, stop_count * 2)  # ~2 minutes per stop
                
                # Build description with intermediate stops
                description = f"Stay on until {direct_route['to_stop']}"
                if intermediate_stops:
                    if len(intermediate_stops) <= 3:
                        description += f" via {', '.join(intermediate_stops)}"
                    else:
                        description += f" via {', '.join(intermediate_stops[:2])} and {len(intermediate_stops) - 2} more stops"
                
                itinerary = {
                    "id": str(uuid.uuid4()),
                    "total_duration_minutes": transit_minutes,
                    "walking_minutes": 0,
                    "transit_minutes": transit_minutes,
                    "transfers": 0,
                    "segments": [{
                        "type": "ride",
                        "title": f"Board {direct_route['route_code']}",
                        "description": description,
                        "start_time": preferred_time.strftime("%H:%M"),
                        "end_time": (preferred_time + timedelta(minutes=transit_minutes)).strftime("%H:%M"),
                        "duration_minutes": transit_minutes,
                        "route_code": direct_route["route_code"],
                        "board_stop": direct_route["from_stop"],
                        "alight_stop": direct_route["to_stop"]
                    }]
                }
                itineraries.append(itinerary)
                log.info(f"Added direct route itinerary: {direct_route['route_code']} ({transit_minutes} min, {stop_count} stops)")
        
        # Find alternative routes (routes that go through both stops but in different order, or via transfers)
        # Get all routes that pass through origin
        for route in origin_routes:
            route_full = get_route_by_id(db, route["id"])
            if not route_full:
                continue
            
            # Check if this route also passes through destination
            origin_stop_in_route = next((s for s in route_full["stops"] if s["id"] == origin_stop["id"]), None)
            dest_stop_in_route = next((s for s in route_full["stops"] if s["id"] == dest_stop["id"]), None)
            
            if origin_stop_in_route and dest_stop_in_route:
                origin_seq = origin_stop_in_route.get("sequence", 0)
                dest_seq = dest_stop_in_route.get("sequence", 0)
                
                # Only add if it's a different route than the direct one
                if route["id"] != direct_route.get("route_id"):
                    # Allow bidirectional travel (trains/buses can go both directions)
                    is_forward = dest_seq > origin_seq
                    
                    # Get all intermediate stops in sequence order
                    intermediate_stops = []
                    for stop in sorted(route_full["stops"], key=lambda s: s.get("sequence", 0)):
                        stop_seq = stop.get("sequence", 0)
                        if is_forward:
                            if origin_seq < stop_seq < dest_seq:
                                intermediate_stops.append(stop["name"])
                        else:
                            # Reverse direction
                            if dest_seq < stop_seq < origin_seq:
                                intermediate_stops.append(stop["name"])
                    
                    stop_count = abs(dest_seq - origin_seq)
                    transit_minutes = max(5, stop_count * 2)
                    
                    description = f"Stay on until {dest_stop_in_route['name']}"
                    if intermediate_stops:
                        if len(intermediate_stops) <= 3:
                            description += f" via {', '.join(intermediate_stops)}"
                        else:
                            description += f" via {', '.join(intermediate_stops[:2])} and {len(intermediate_stops) - 2} more stops"
                    
                    itinerary = {
                        "id": str(uuid.uuid4()),
                        "total_duration_minutes": transit_minutes,
                        "walking_minutes": 0,
                        "transit_minutes": transit_minutes,
                        "transfers": 0,
                        "segments": [{
                            "type": "ride",
                            "title": f"Board {route['code']}",
                            "description": description,
                            "start_time": preferred_time.strftime("%H:%M"),
                            "end_time": (preferred_time + timedelta(minutes=transit_minutes)).strftime("%H:%M"),
                            "duration_minutes": transit_minutes,
                            "route_code": route["code"],
                            "board_stop": origin_stop_in_route["name"],
                            "alight_stop": dest_stop_in_route["name"]
                        }]
                    }
                    itineraries.append(itinerary)
                    log.info(f"Added alternative route itinerary: {route['code']} ({transit_minutes} min, {stop_count} stops)")
        
        # Sort by duration (shortest first)
        itineraries.sort(key=lambda x: x["total_duration_minutes"])
        
        return itineraries[:5]  # Return top 5 options
        
    except Exception as e:
        log.error(f"Error planning journey: {str(e)}")
        return []

