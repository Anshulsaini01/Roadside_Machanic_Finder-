-- Clear existing data
TRUNCATE TABLE "ServiceRequests", "Mechanics", "Travelers" CASCADE;

-- Insert Mock Travelers
INSERT INTO "Travelers" ("id", "name", "phone", "current_location") VALUES
('11111111-1111-1111-1111-111111111111', 'John Traveler', '+155501001', ST_SetSRID(ST_MakePoint(-122.4194, 37.7749), 4326)), -- SF Center
('22222222-2222-2222-2222-222222222222', 'Alice Traveler', '+155501002', ST_SetSRID(ST_MakePoint(-122.4090, 37.7830), 4326)); -- Near Union Square

-- Insert Mock Mechanics
-- 1. Active Car Mechanic (1.2 km away)
INSERT INTO "Mechanics" ("id", "name", "phone", "vehicle_type_specialty", "online_status", "current_location") VALUES
('a1111111-1111-1111-1111-111111111111', 'Fast Fix Car Service', '+155502001', 'car', true, ST_SetSRID(ST_MakePoint(-122.4084, 37.7701), 4326));

-- 2. Active Car Mechanic (3.5 km away)
INSERT INTO "Mechanics" ("id", "name", "phone", "vehicle_type_specialty", "online_status", "current_location") VALUES
('a2222222-2222-2222-2222-222222222222', 'Precision Auto Mechanic', '+155502002', 'car', true, ST_SetSRID(ST_MakePoint(-122.3855, 37.7602), 4326));

-- 3. Active Bike Mechanic (0.8 km away)
INSERT INTO "Mechanics" ("id", "name", "phone", "vehicle_type_specialty", "online_status", "current_location") VALUES
('a3333333-3333-3333-3333-333333333333', 'Cycle Doctor', '+155502003', 'bike', true, ST_SetSRID(ST_MakePoint(-122.4250, 37.7800), 4326));

-- 4. Offline Car Mechanic (0.5 km away - should NOT match since offline)
INSERT INTO "Mechanics" ("id", "name", "phone", "vehicle_type_specialty", "online_status", "current_location") VALUES
('a4444444-4444-4444-4444-444444444444', 'Nearby Offline Mechanic', '+155502004', 'car', false, ST_SetSRID(ST_MakePoint(-122.4150, 37.7750), 4326));

-- 5. Active Car Mechanic (12 km away - should NOT match since outside 10km limit)
INSERT INTO "Mechanics" ("id", "name", "phone", "vehicle_type_specialty", "online_status", "current_location") VALUES
('a5555555-5555-5555-5555-555555555555', 'Far Car Service', '+155502005', 'car', true, ST_SetSRID(ST_MakePoint(-122.2855, 37.8044), 4326)); -- Oakland
