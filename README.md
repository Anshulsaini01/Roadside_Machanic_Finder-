# Antigravity Emergency Roadside Mechanic Finder MVP

An on-demand, location-based mobile application MVP connecting stranded travelers with nearby, active, specialized mechanics within a 10km radius. 

This repository houses the complete, operational, multi-agent developed codebase.

---

## 🏗️ Project Architecture & Agent Roles

The codebase was initialized using a parallel multi-agent workflow split across four specific domains:

1. **DATABASE AGENT**: Configured a PostgreSQL schema using the `PostGIS` geospatial extension. Created relational mappings for `Travelers`, `Mechanics` (tracking online status and vehicle specialties like `car`, `bike`, `truck`), and `ServiceRequests` using coordinate point geometries.
2. **BACKEND AGENT**: Built a Node.js + Express API server integrated with Socket.io. Configured a radial SQL lookup utilizing PostGIS `ST_DWithin` and `ST_Distance` to return matching responders. Created an automatic in-memory fallback using the Haversine formula to run test environments instantly without external PostgreSQL setups.
3. **FRONTEND AGENT**: Built a clean, single-codebase Flutter app featuring a dual-role entry point. The **Traveler View** enables emergency "One-Tap Help" GPS pings and monitors incoming mechanic positions. The **Mechanic View** provides an "Online/Offline" status switch and displays routing lines toward stranded motorists.
4. **QA AGENT**: Formulated mock client scripts and integration tests asserting match-making boundaries, socket handshakes, location updates, and service completions.

---

## 📂 Repository Layout

```text
anti gravity/
├── db/
│   ├── schema.sql           # PostGIS database table definitions and spatial indexes
│   └── seed.sql             # Mock data seeding San Francisco area coordinates
├── backend/
│   ├── public/
│   │   └── index.html       # Premium interactive dual-client web simulation UI
│   ├── .env.example         # Template for environment configuration
│   ├── db.js                # Database client with Postgres/PostGIS & In-Memory fallback
│   ├── package.json         # Node.js backend & testing configuration
│   ├── server.js            # Express API & Socket.io server logic
│   └── test-matching.js     # Automated integration test suite (QA Agent)
└── frontend/
    └── flutter_app/
        ├── pubspec.yaml     # Flutter dependencies configuration
        └── lib/
            ├── main.dart    # Theme configs, App entry, and Role selector
            └── screens/
                ├── traveler_view.dart  # Stranded traveler help requester
                └── mechanic_view.dart  # Responding mechanic navigation map
```

---

## ⚙️ Quick Start (Local Setup)

### Prerequisites
- [Node.js](https://nodejs.org/) (v18.0.0 or higher)
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (for mobile application)
- [PostgreSQL](https://www.postgresql.org/download/) with **PostGIS** extension (optional, the backend falls back to a sandbox memory engine automatically if omitted)

---

### 1. Database Setup (Optional)
If running a local PostgreSQL instance:
1. Log into your psql terminal and create a database:
   ```sql
   CREATE DATABASE mechanic_rescue_db;
   ```
2. Enable PostGIS and load schema:
   ```bash
   psql -d mechanic_rescue_db -f db/schema.sql
   ```
3. Load test seed values:
   ```bash
   psql -d mechanic_rescue_db -f db/seed.sql
   ```
4. Copy the environment template in the backend:
   ```bash
   cp backend/.env.example backend/.env
   ```
   Modify `DATABASE_URL` in `backend/.env` with your Postgres connection details.

---

### 2. Backend Server & Visual Simulator
1. Navigate to the backend folder:
   ```bash
   cd backend
   ```
2. Install dependencies:
   ```bash
   npm install
   ```
3. Boot the server:
   ```bash
   npm start
   ```
   *The server will start at **http://localhost:3000**.*
4. Open **http://localhost:3000** in your browser. This serves a premium side-by-side simulation dashboard where you can toggle status, select vehicles, double-click maps to update GPS, and trigger rescues in real time.

---

### 3. Running Automated Integration Tests (QA Verification)
The QA Agent wrote a script that boots the server, mocks traveler/mechanic sockets, and verifies all matching boundaries.
To run the test suite:
1. Ensure the backend dependencies are installed.
2. In the `backend/` folder, run:
   ```bash
   npm test
   ```
3. Watch the terminal execute location updates, assert 404/200 returns, and close cleanly.

---

### 4. Running the Flutter App (Mobile Clients)
The mobile app is built in Flutter using an open-source mapping engine (`flutter_map`) which operates without private mapping API keys.
1. Navigate to the app folder:
   ```bash
   cd frontend/flutter_app
   ```
2. Fetch package dependencies:
   ```bash
   flutter pub get
   ```
3. Run the app on an emulator, connected device, or web browser:
   ```bash
   flutter run
   ```
4. Tap the selector card on start to launch the interface either as the **Traveler** (requires GPS) or the **Mechanic** (updates stream via WebSockets).
