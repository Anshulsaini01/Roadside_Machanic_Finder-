const { Pool } = require('pg');

const useRealDB = process.env.DATABASE_URL ? true : false;
let pool = null;

if (useRealDB) {
  console.log('Database configuration found. Initializing PostgreSQL pool...');
  pool = new Pool({
    connectionString: process.env.DATABASE_URL,
    ssl: process.env.DB_SSL === 'true' ? { rejectUnauthorized: false } : false
  });
  initRealDBSchema();
} else {
  console.warn('⚠️ No DATABASE_URL found. Initializing IN-MEMORY GEOSPATIAL DATABASE for sandbox testing.');
}

async function initRealDBSchema() {
  try {
    console.log('Checking database tables and schema...');
    // Enable PostGIS extension if not enabled
    await pool.query('CREATE EXTENSION IF NOT EXISTS postgis;');
    
    // Create Travelers Table
    await pool.query(`
      CREATE TABLE IF NOT EXISTS "Travelers" (
        id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
        name VARCHAR(255) NOT NULL,
        phone VARCHAR(50) UNIQUE NOT NULL,
        current_location GEOGRAPHY(Point, 4326),
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );
    `);

    // Create Mechanics Table
    await pool.query(`
      CREATE TABLE IF NOT EXISTS "Mechanics" (
        id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
        name VARCHAR(255) NOT NULL,
        phone VARCHAR(50) UNIQUE NOT NULL,
        vehicle_type_specialty VARCHAR(50) NOT NULL,
        online_status BOOLEAN DEFAULT false,
        current_location GEOGRAPHY(Point, 4326),
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );
    `);

    // Create ServiceRequests Table
    await pool.query(`
      CREATE TABLE IF NOT EXISTS "ServiceRequests" (
        id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
        traveler_id UUID REFERENCES "Travelers"(id) ON DELETE CASCADE,
        mechanic_id UUID REFERENCES "Mechanics"(id) ON DELETE SET NULL,
        vehicle_type VARCHAR(50) NOT NULL,
        status VARCHAR(50) DEFAULT 'pending',
        pickup_location GEOGRAPHY(Point, 4326),
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      );
    `);

    // Create spatial indices for performance
    await pool.query('CREATE INDEX IF NOT EXISTS travelers_location_idx ON "Travelers" USING GIST (current_location);');
    await pool.query('CREATE INDEX IF NOT EXISTS mechanics_location_idx ON "Mechanics" USING GIST (current_location);');
    await pool.query('CREATE INDEX IF NOT EXISTS requests_location_idx ON "ServiceRequests" USING GIST (pickup_location);');

    console.log('✅ PostgreSQL + PostGIS database schema initialized successfully.');
  } catch (err) {
    console.error('❌ Error initializing database schema:', err.message);
  }
}

// In-Memory Database (used when Postgres is not available)
const mockDB = {
  travelers: {
    '11111111-1111-1111-1111-111111111111': {
      id: '11111111-1111-1111-1111-111111111111',
      name: 'John Traveler',
      phone: '+155501001',
      latitude: 29.9640,
      longitude: 77.5460
    },
    '22222222-2222-2222-2222-222222222222': {
      id: '22222222-2222-2222-2222-222222222222',
      name: 'Alice Traveler',
      phone: '+155501002',
      latitude: 29.9710,
      longitude: 77.5380
    }
  },
  mechanics: {
    'a1111111-1111-1111-1111-111111111111': {
      id: 'a1111111-1111-1111-1111-111111111111',
      name: 'Fast Fix Car Service',
      phone: '+155502001',
      vehicle_type_specialty: 'car',
      online_status: true,
      latitude: 29.9610,
      longitude: 77.5480
    },
    'a2222222-2222-2222-2222-222222222222': {
      id: 'a2222222-2222-2222-2222-222222222222',
      name: 'Precision Auto Mechanic',
      phone: '+155502002',
      vehicle_type_specialty: 'car',
      online_status: true,
      latitude: 29.9550,
      longitude: 77.5420
    },
    'a3333333-3333-3333-3333-333333333333': {
      id: 'a3333333-3333-3333-3333-333333333333',
      name: 'Cycle Doctor',
      phone: '+155502003',
      vehicle_type_specialty: 'bike',
      online_status: true,
      latitude: 29.9700,
      longitude: 77.5500
    },
    'a4444444-4444-4444-4444-444444444444': {
      id: 'a4444444-4444-4444-4444-444444444444',
      name: 'Nearby Offline Mechanic',
      phone: '+155502004',
      vehicle_type_specialty: 'car',
      online_status: false,
      latitude: 29.9650,
      longitude: 77.5400
    },
    'a5555555-5555-5555-5555-555555555555': {
      id: 'a5555555-5555-5555-5555-555555555555',
      name: 'Far Car Service',
      phone: '+155502005',
      vehicle_type_specialty: 'car',
      online_status: true,
      latitude: 30.0200,
      longitude: 77.6200
    }
  },
  serviceRequests: {}
};

// Haversine formula to compute distance between two points in kilometers
function haversineDistance(lon1, lat1, lon2, lat2) {
  const R = 6371; // Radius of Earth in kilometers
  const dLat = (lat2 - lat1) * Math.PI / 180;
  const dLon = (lon2 - lon1) * Math.PI / 180;
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(lat1 * Math.PI / 180) * Math.cos(lat2 * Math.PI / 180) *
    Math.sin(dLon / 2) * Math.sin(dLon / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return R * c; // Distance in km
}

/**
 * Finds the nearest active, matching mechanic within a 10km radius
 */
async function findNearestMechanic(longitude, latitude, vehicleType) {
  if (useRealDB) {
    const query = `
      SELECT id, name, phone, vehicle_type_specialty, online_status,
             ST_X(current_location::geometry) as longitude,
             ST_Y(current_location::geometry) as latitude,
             ST_Distance(current_location, ST_SetSRID(ST_MakePoint($1, $2), 4326)::geography) as distance_meters
      FROM "Mechanics"
      WHERE online_status = true
        AND vehicle_type_specialty = $3
        AND ST_DWithin(current_location, ST_SetSRID(ST_MakePoint($1, $2), 4326)::geography, 10000)
      ORDER BY distance_meters ASC
      LIMIT 1;
    `;
    const res = await pool.query(query, [longitude, latitude, vehicleType]);
    if (res.rows.length > 0) {
      const mechanic = res.rows[0];
      return {
        id: mechanic.id,
        name: mechanic.name,
        phone: mechanic.phone,
        vehicle_type_specialty: mechanic.vehicle_type_specialty,
        online_status: mechanic.online_status,
        latitude: parseFloat(mechanic.latitude),
        longitude: parseFloat(mechanic.longitude),
        distanceKm: mechanic.distance_meters / 1000
      };
    }
    return null;
  } else {
    // In-memory matching logic
    let closestMechanic = null;
    let minDistance = 10.0; // 10 km limit

    for (const id in mockDB.mechanics) {
      const mechanic = mockDB.mechanics[id];
      if (mechanic.online_status && mechanic.vehicle_type_specialty === vehicleType) {
        const dist = haversineDistance(longitude, latitude, mechanic.longitude, mechanic.latitude);
        if (dist <= 10.0 && dist < minDistance) {
          minDistance = dist;
          closestMechanic = { ...mechanic, distanceKm: dist };
        }
      }
    }
    return closestMechanic;
  }
}

/**
 * Creates a service request
 */
async function createServiceRequest(travelerId, vehicleType, longitude, latitude, mechanicId = null) {
  const status = 'pending';
  if (useRealDB) {
    const query = `
      INSERT INTO "ServiceRequests" (traveler_id, mechanic_id, vehicle_type, pickup_location, status)
      VALUES ($1, $2, $3, ST_SetSRID(ST_MakePoint($4, $5), 4326), $6)
      RETURNING id, traveler_id, mechanic_id, vehicle_type, status, 
                ST_X(pickup_location::geometry) as longitude,
                ST_Y(pickup_location::geometry) as latitude,
                created_at;
    `;
    const res = await pool.query(query, [travelerId, mechanicId, vehicleType, longitude, latitude, status]);
    return res.rows[0];
  } else {
    const id = `req-${Date.now()}-${Math.random().toString(36).substr(2, 9)}`;
    const newRequest = {
      id,
      traveler_id: travelerId,
      mechanic_id: mechanicId,
      vehicle_type: vehicleType,
      latitude,
      longitude,
      status,
      created_at: new Date().toISOString()
    };
    mockDB.serviceRequests[id] = newRequest;
    return newRequest;
  }
}

/**
 * Updates mechanic online/offline status
 */
async function updateMechanicStatus(mechanicId, onlineStatus) {
  if (useRealDB) {
    const query = `
      UPDATE "Mechanics"
      SET online_status = $1, updated_at = CURRENT_TIMESTAMP
      WHERE id = $2
      RETURNING id, name, online_status;
    `;
    const res = await pool.query(query, [onlineStatus, mechanicId]);
    return res.rows[0];
  } else {
    if (mockDB.mechanics[mechanicId]) {
      mockDB.mechanics[mechanicId].online_status = onlineStatus;
      return mockDB.mechanics[mechanicId];
    }
    // If not found in seed, dynamically create it for testing
    mockDB.mechanics[mechanicId] = {
      id: mechanicId,
      name: 'Dynamic Mechanic',
      phone: '+155599999',
      vehicle_type_specialty: 'car',
      online_status: onlineStatus,
      latitude: 29.9640,
      longitude: 77.5460
    };
    return mockDB.mechanics[mechanicId];
  }
}

/**
 * Updates mechanic real-time coordinate position
 */
async function updateMechanicLocation(mechanicId, longitude, latitude) {
  if (useRealDB) {
    const query = `
      UPDATE "Mechanics"
      SET current_location = ST_SetSRID(ST_MakePoint($1, $2), 4326), updated_at = CURRENT_TIMESTAMP
      WHERE id = $3
      RETURNING id, name, ST_X(current_location::geometry) as longitude, ST_Y(current_location::geometry) as latitude;
    `;
    const res = await pool.query(query, [longitude, latitude, mechanicId]);
    return res.rows[0];
  } else {
    if (mockDB.mechanics[mechanicId]) {
      mockDB.mechanics[mechanicId].longitude = longitude;
      mockDB.mechanics[mechanicId].latitude = latitude;
      return mockDB.mechanics[mechanicId];
    }
    return null;
  }
}

/**
 * Updates traveler real-time coordinate position
 */
async function updateTravelerLocation(travelerId, longitude, latitude) {
  if (useRealDB) {
    const query = `
      UPDATE "Travelers"
      SET current_location = ST_SetSRID(ST_MakePoint($1, $2), 4326), updated_at = CURRENT_TIMESTAMP
      WHERE id = $3
      RETURNING id, name, ST_X(current_location::geometry) as longitude, ST_Y(current_location::geometry) as latitude;
    `;
    const res = await pool.query(query, [longitude, latitude, travelerId]);
    return res.rows[0];
  } else {
    if (mockDB.travelers[travelerId]) {
      mockDB.travelers[travelerId].longitude = longitude;
      mockDB.travelers[travelerId].latitude = latitude;
      return mockDB.travelers[travelerId];
    }
    return null;
  }
}

/**
 * Updates a service request's status and assigned mechanic
 */
async function updateServiceRequestStatus(requestId, status, mechanicId = null) {
  if (useRealDB) {
    let query = '';
    let params = [];
    if (mechanicId) {
      query = `
        UPDATE "ServiceRequests"
        SET status = $1, mechanic_id = $2, updated_at = CURRENT_TIMESTAMP
        WHERE id = $3
        RETURNING *;
      `;
      params = [status, mechanicId, requestId];
    } else {
      query = `
        UPDATE "ServiceRequests"
        SET status = $1, updated_at = CURRENT_TIMESTAMP
        WHERE id = $2
        RETURNING *;
      `;
      params = [status, requestId];
    }
    const res = await pool.query(query, params);
    return res.rows[0];
  } else {
    if (mockDB.serviceRequests[requestId]) {
      mockDB.serviceRequests[requestId].status = status;
      if (mechanicId) {
        mockDB.serviceRequests[requestId].mechanic_id = mechanicId;
      }
      return mockDB.serviceRequests[requestId];
    }
    return null;
  }
}

/**
 * Registers a new traveler
 */
async function registerTraveler(name, phone, longitude, latitude) {
  if (useRealDB) {
    const query = `
      INSERT INTO "Travelers" (name, phone, current_location)
      VALUES ($1, $2, ST_SetSRID(ST_MakePoint($3, $4), 4326))
      RETURNING id, name, phone, 
                ST_X(current_location::geometry) as longitude, 
                ST_Y(current_location::geometry) as latitude;
    `;
    const res = await pool.query(query, [name, phone, longitude, latitude]);
    return res.rows[0];
  } else {
    const id = `trav-${Date.now()}-${Math.random().toString(36).substr(2, 9)}`;
    const newTraveler = { id, name, phone, longitude, latitude };
    mockDB.travelers[id] = newTraveler;
    return newTraveler;
  }
}

/**
 * Registers a new mechanic
 */
async function registerMechanic(name, phone, vehicleTypeSpecialty, longitude, latitude) {
  if (useRealDB) {
    const query = `
      INSERT INTO "Mechanics" (name, phone, vehicle_type_specialty, online_status, current_location)
      VALUES ($1, $2, $3, false, ST_SetSRID(ST_MakePoint($4, $5), 4326))
      RETURNING id, name, phone, vehicle_type_specialty, online_status, 
                ST_X(current_location::geometry) as longitude, 
                ST_Y(current_location::geometry) as latitude;
    `;
    const res = await pool.query(query, [name, phone, vehicleTypeSpecialty, longitude, latitude]);
    return res.rows[0];
  } else {
    const id = `mech-${Date.now()}-${Math.random().toString(36).substr(2, 9)}`;
    const newMechanic = { id, name, phone, vehicle_type_specialty: vehicleTypeSpecialty, online_status: false, longitude, latitude };
    mockDB.mechanics[id] = newMechanic;
    return newMechanic;
  }
}

module.exports = {
  findNearestMechanic,
  createServiceRequest,
  updateMechanicStatus,
  updateMechanicLocation,
  updateTravelerLocation,
  updateServiceRequestStatus,
  registerTraveler,
  registerMechanic,
  mockDB,
  useRealDB,
  pool
};
