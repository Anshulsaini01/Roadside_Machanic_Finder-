-- Enable PostGIS extension for geospatial queries
CREATE EXTENSION IF NOT EXISTS postgis;

-- Drop tables if they exist (for easy resetting)
DROP TABLE IF EXISTS "ServiceRequests" CASCADE;
DROP TABLE IF EXISTS "Mechanics" CASCADE;
DROP TABLE IF EXISTS "Travelers" CASCADE;

-- Table for Travelers
CREATE TABLE "Travelers" (
    "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    "name" VARCHAR(255) NOT NULL,
    "phone" VARCHAR(50) NOT NULL,
    "current_location" GEOMETRY(Point, 4326),
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Table for Mechanics
CREATE TABLE "Mechanics" (
    "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    "name" VARCHAR(255) NOT NULL,
    "phone" VARCHAR(50) NOT NULL,
    "vehicle_type_specialty" VARCHAR(50) NOT NULL, -- 'car', 'bike', 'truck', etc.
    "online_status" BOOLEAN DEFAULT false,
    "current_location" GEOMETRY(Point, 4326),
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Table for Service Requests
CREATE TABLE "ServiceRequests" (
    "id" UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    "traveler_id" UUID NOT NULL REFERENCES "Travelers"("id") ON DELETE CASCADE,
    "mechanic_id" UUID REFERENCES "Mechanics"("id") ON DELETE SET NULL,
    "vehicle_type" VARCHAR(50) NOT NULL,
    "pickup_location" GEOMETRY(Point, 4326) NOT NULL,
    "status" VARCHAR(50) DEFAULT 'pending', -- 'pending', 'accepted', 'completed', 'cancelled'
    "created_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Spatial Indexes to optimize geospatial queries
CREATE INDEX "idx_travelers_location" ON "Travelers" USING GIST ("current_location");
CREATE INDEX "idx_mechanics_location" ON "Mechanics" USING GIST ("current_location");
CREATE INDEX "idx_requests_location" ON "ServiceRequests" USING GIST ("pickup_location");

-- Automatically update timestamps trigger helper
CREATE OR REPLACE FUNCTION update_modified_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = now();
    RETURN NEW;
END;
$$ language 'plpgsql';

-- Add timestamp triggers
CREATE TRIGGER update_travelers_modtime BEFORE UPDATE ON "Travelers" FOR EACH ROW EXECUTE PROCEDURE update_modified_column();
CREATE TRIGGER update_mechanics_modtime BEFORE UPDATE ON "Mechanics" FOR EACH ROW EXECUTE PROCEDURE update_modified_column();
CREATE TRIGGER update_requests_modtime BEFORE UPDATE ON "ServiceRequests" FOR EACH ROW EXECUTE PROCEDURE update_modified_column();
