<p align="center">
  <img src="bus_kar/assets/images/app_logo.jpeg" alt="BusKar logo" width="140">
</p>

<h1 align="center">BusKar</h1>

<p align="center">
  A public transit companion app for Lahore, Pakistan.<br>
  Browse Orange Line, Metro Bus and Speedo feeder routes, find nearby stops and plan a trip.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.35-02569B?logo=flutter&logoColor=white" alt="Flutter 3.35">
  <img src="https://img.shields.io/badge/FastAPI-0.123-009688?logo=fastapi&logoColor=white" alt="FastAPI 0.123">
  <img src="https://img.shields.io/badge/MySQL-8-4479A1?logo=mysql&logoColor=white" alt="MySQL 8">
  <img src="https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white" alt="Android">
</p>

## Overview

Lahore's public transport is split across separate systems, and route information is hard to find in one place. BusKar brings three of them into a single Android app backed by a REST API.

It was built by a team of three as a semester project for a mobile application development course, and tested on our own Android phones.

## Features

- **Route browser**: all routes with stops, timetables, frequency and operating hours, filtered by transit system
- **Journey planner**: pick an origin and a destination to see direct routes, estimated travel time and the trip drawn on a map
- **Nearby stops**: uses GPS to list the closest stops, the routes serving them and the distance to each
- **Maps**: route lines and stop markers on Google Maps, with a shortcut to open the route in the Google Maps app
- **Accounts**: registration and login with JWT authentication and bcrypt password hashing
- **Favourites**: save routes to your profile, stored on the server
- **Light and dark themes**
- **Demo mode**: runs on built-in sample data with no backend

## Tech stack

| Layer | Technology |
| --- | --- |
| Mobile app | Flutter, Dart, Riverpod (state), go_router (navigation), Dio (HTTP) |
| Maps and location | Google Maps SDK, Directions API, Distance Matrix API, Geolocator |
| Backend | Python, FastAPI, Pydantic |
| Database | MySQL 8, PyMySQL |
| Auth | JWT access and refresh tokens, bcrypt |

## Architecture

```mermaid
flowchart LR
    A[Flutter app] -->|REST / JSON| B[FastAPI backend]
    B --> C[(MySQL)]
    A -->|Maps, directions, distances| D[Google Maps Platform]
```

```
.
├── backend/
│   ├── app/
│   │   ├── controllers/     # API endpoints
│   │   ├── services/        # Business logic, including the journey planner
│   │   ├── models/          # Request and response schemas
│   │   └── database/        # MySQL connection handling
│   ├── database/            # schema.sql and seed.sql
│   ├── scripts/             # setup_database.py
│   └── main.py
└── bus_kar/
    └── lib/
        ├── core/            # Config, routing, theme, shared widgets
        ├── data/            # Models and API services
        └── features/        # auth, home, planner, profile, routes, settings
```

## Getting started

### Try the app in demo mode

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.35 or later and an Android phone or emulator.

```bash
cd bus_kar
cp .env.example .env
flutter pub get
flutter run
```

The example configuration has `USE_MOCK_DATA=true`, so no backend is needed. Log in with the pre-filled `test@example.com` account.

### Run the full stack

**1. Backend** (Python 3.10+ and a running MySQL 8 server)

```bash
cd backend
python -m venv venv
venv\Scripts\activate          # macOS/Linux: source venv/bin/activate
pip install -r requirements.txt
cp .env.example .env           # then set DATABASE_PASSWORD and JWT_SECRET_KEY
python scripts/setup_database.py --demo-user
python main.py
```

The setup script creates the database, its tables and the transit data. `--demo-user` also adds `test@example.com` / `password123` for local testing. Interactive API docs are at <http://localhost:8000/docs>.

**2. App**: edit `bus_kar/.env`

| Variable | Value |
| --- | --- |
| `USE_MOCK_DATA` | `false` |
| `API_BASE_URL` | `http://localhost:8000` on an emulator, or `http://<your computer's LAN IP>:8000` on a phone on the same Wi-Fi |
| `GOOGLE_MAPS_API_KEY` | Your own key, required for the map screens |

Then run `flutter run` from `bus_kar/`.

## API

| Method | Endpoint | Description |
| --- | --- | --- |
| `POST` | `/auth/register` | Create an account |
| `POST` | `/auth/login` | Get access and refresh tokens |
| `POST` | `/auth/refresh` | Exchange a refresh token for new tokens |
| `GET` / `PUT` | `/user/me` | Read or update the profile and favourites (requires login) |
| `GET` | `/routes` | List routes, optionally by `system` (`feeder`, `metro`, `orangeLine`) |
| `GET` | `/routes/{id}` | Route details with stops and timetable |
| `GET` | `/routes/search?query=` | Search by route code or name |
| `GET` | `/stops/nearby?lat=&lng=&radius_km=` | Stops around a location |
| `POST` | `/planner` | Plan a trip between two stops or coordinates |
| `GET` | `/health` | Server and database status |

## Data

The seed data covers 7 routes and 66 stops: the Orange Line (26 stations), 5 Speedo feeder routes and a simplified 6-stop Metro Bus line. It was collected by hand for coursework, so coordinates and timetables are approximate and should not be used for real travel.

## Limitations and next steps

- The planner finds direct routes only. Trips that need a change between lines are the natural next step.
- Travel times are estimated from the number of stops, not from live data.
- Metro Bus needs its full station list.
- Profile editing, password recovery and notifications are placeholders in the UI.
