require('dotenv').config();
const express = require('express');
const http = require('http');
const socketIo = require('socket.io');
const cors = require('cors');
const db = require('./db');

const app = express();
app.use(cors());
app.use(express.json());

// Serve premium interactive simulation dashboard
app.use(express.static('public'));

const server = http.createServer(app);
const io = socketIo(server, {
  cors: {
    origin: '*',
    methods: ['GET', 'POST']
  }
});

// Port configuration
const PORT = process.env.PORT || 3000;

// Registry to track active socket connections by user ID
const userSockets = new Map(); // userId -> socketId
const activeRequests = new Map(); // requestId -> request details (travelerId, mechanicId, etc.)

/**
 * HTTP API POST /api/request-help
 * Finds the nearest active, matching mechanic within 10km radius and creates a service request
 */
app.post('/api/request-help', async (req, res) => {
  try {
    const { travelerId, vehicleType, latitude, longitude } = req.body;

    if (!travelerId || !vehicleType || latitude === undefined || longitude === undefined) {
      return res.status(400).json({
        success: false,
        message: 'Missing required parameters. travelerId, vehicleType, latitude, and longitude are required.'
      });
    }

    const lat = parseFloat(latitude);
    const lon = parseFloat(longitude);

    console.log(`[API] Traveler ${travelerId} requested emergency help for vehicle type '${vehicleType}' at (${lat}, ${lon})`);

    // Use PostGIS/In-Memory logic to locate nearest matching online mechanic within 10km
    const matchedMechanic = await db.findNearestMechanic(lon, lat, vehicleType);

    if (!matchedMechanic) {
      // Create a service request that failed to match
      const failedRequest = await db.createServiceRequest(travelerId, vehicleType, lon, lat, null);
      await db.updateServiceRequestStatus(failedRequest.id, 'failed');
      
      console.log(`[API] Match failed for traveler ${travelerId}: No online mechanics matching specialty '${vehicleType}' within 10km.`);
      return res.status(404).json({
        success: false,
        message: `No active mechanics specializing in '${vehicleType}' found within a 10km radius.`,
        requestId: failedRequest.id
      });
    }

    console.log(`[API] Match found! Mechanic ${matchedMechanic.name} (${matchedMechanic.id}) is ${matchedMechanic.distanceKm.toFixed(2)}km away.`);

    // Create the service request record linking traveler and matched mechanic
    const request = await db.createServiceRequest(travelerId, vehicleType, lon, lat, matchedMechanic.id);
    
    // Track in active memory
    activeRequests.set(request.id, {
      requestId: request.id,
      travelerId,
      mechanicId: matchedMechanic.id,
      status: 'pending'
    });

    // Notify the mechanic in real-time via Socket.io if they are online
    const mechanicSocketId = userSockets.get(matchedMechanic.id);
    if (mechanicSocketId) {
      console.log(`[Socket] Sending alert to mechanic ${matchedMechanic.id} via socket ${mechanicSocketId}`);
      io.to(mechanicSocketId).emit('new-service-dispatch', {
        requestId: request.id,
        travelerId,
        pickupLocation: { latitude: lat, longitude: lon },
        vehicleType
      });
    } else {
      console.log(`[Socket] Warning: Matched mechanic ${matchedMechanic.name} (${matchedMechanic.id}) is online in DB but websocket is disconnected.`);
    }

    // Notify the traveler socket that a mechanic was matched
    const travelerSocketId = userSockets.get(travelerId);
    if (travelerSocketId) {
      io.to(travelerSocketId).emit('mechanic-matched', {
        requestId: request.id,
        mechanic: {
          id: matchedMechanic.id,
          name: matchedMechanic.name,
          phone: matchedMechanic.phone,
          latitude: matchedMechanic.latitude,
          longitude: matchedMechanic.longitude,
          distanceKm: matchedMechanic.distanceKm
        }
      });
    }

    return res.status(200).json({
      success: true,
      message: 'Mechanic matched successfully!',
      request,
      mechanic: matchedMechanic
    });

  } catch (error) {
    console.error('[API] Error handling request-help:', error);
    return res.status(500).json({
      success: false,
      message: 'Internal server error occurred.',
      error: error.message
    });
  }
});

/**
 * HTTP API POST /api/register/traveler
 * Registers a new traveler dynamically
 */
app.post('/api/register/traveler', async (req, res) => {
  try {
    const { name, phone, latitude, longitude } = req.body;
    if (!name || !phone || latitude === undefined || longitude === undefined) {
      return res.status(400).json({ success: false, message: 'name, phone, latitude, and longitude are required.' });
    }
    const traveler = await db.registerTraveler(name, phone, parseFloat(longitude), parseFloat(latitude));
    console.log(`[API] Registered new Traveler: ${traveler.name} (${traveler.id})`);
    return res.status(201).json({ success: true, traveler });
  } catch (error) {
    console.error('[API] Error registering traveler:', error);
    return res.status(500).json({ success: false, error: error.message });
  }
});

/**
 * HTTP API POST /api/register/mechanic
 * Registers a new mechanic dynamically
 */
app.post('/api/register/mechanic', async (req, res) => {
  try {
    const { name, phone, vehicleTypeSpecialty, latitude, longitude } = req.body;
    if (!name || !phone || !vehicleTypeSpecialty || latitude === undefined || longitude === undefined) {
      return res.status(400).json({ success: false, message: 'name, phone, vehicleTypeSpecialty, latitude, and longitude are required.' });
    }
    const mechanic = await db.registerMechanic(name, phone, vehicleTypeSpecialty, parseFloat(longitude), parseFloat(latitude));
    console.log(`[API] Registered new Mechanic: ${mechanic.name} (${mechanic.id})`);
    return res.status(201).json({ success: true, mechanic });
  } catch (error) {
    console.error('[API] Error registering mechanic:', error);
    return res.status(500).json({ success: false, error: error.message });
  }
});

/**
 * HTTP API GET /api/debug-db
 * Returns active database state (either PostGIS tables or Mock In-Memory DB)
 */
app.get('/api/debug-db', async (req, res) => {
  try {
    if (db.useRealDB) {
      const travelers = await db.pool.query('SELECT id, name, phone, ST_AsText(current_location) as location, created_at FROM "Travelers"');
      const mechanics = await db.pool.query('SELECT id, name, phone, vehicle_type_specialty, online_status, ST_AsText(current_location) as location, created_at FROM "Mechanics"');
      const requests = await db.pool.query('SELECT id, traveler_id, mechanic_id, vehicle_type, status, ST_AsText(pickup_location) as location, created_at FROM "ServiceRequests"');
      return res.status(200).json({
        database: 'PostgreSQL + PostGIS',
        travelers: travelers.rows,
        mechanics: mechanics.rows,
        serviceRequests: requests.rows
      });
    } else {
      return res.status(200).json({
        database: 'Mock In-Memory Sandbox',
        travelers: Object.values(db.mockDB.travelers),
        mechanics: Object.values(db.mockDB.mechanics),
        serviceRequests: Object.values(db.mockDB.serviceRequests)
      });
    }
  } catch (error) {
    console.error('[API] Error fetching debug database:', error);
    return res.status(500).json({ success: false, error: error.message });
  }
});

/**
 * Socket.io connections handling
 */
io.on('connection', (socket) => {
  console.log(`[Socket] Client connected: ${socket.id}`);

  // 1. Join Socket Session and register role
  socket.on('join-session', ({ userId, role }) => {
    if (!userId || !role) return;
    
    userSockets.set(userId, socket.id);
    socket.userId = userId;
    socket.role = role;
    
    console.log(`[Socket] Registered User ${userId} as ${role} (Socket: ${socket.id})`);
    
    // Send acknowledgement
    socket.emit('session-registered', { success: true });
  });

  // 2. Real-time Location Updates
  socket.on('update-location', async ({ userId, role, latitude, longitude }) => {
    if (!userId || !role || latitude === undefined || longitude === undefined) return;
    
    const lat = parseFloat(latitude);
    const lon = parseFloat(longitude);
    
    // Update coordinates in Database (or In-Memory)
    if (role === 'mechanic') {
      await db.updateMechanicLocation(userId, lon, lat);
      
      // Check if this mechanic is assigned to any active service requests
      for (const [requestId, details] of activeRequests.entries()) {
        if (details.mechanicId === userId && (details.status === 'pending' || details.status === 'accepted')) {
          // Stream the new coordinates to the traveler
          const travelerSocketId = userSockets.get(details.travelerId);
          if (travelerSocketId) {
            io.to(travelerSocketId).emit('mechanic-location-update', {
              requestId,
              mechanicId: userId,
              latitude: lat,
              longitude: lon
            });
          }
        }
      }
    } else if (role === 'traveler') {
      await db.updateTravelerLocation(userId, lon, lat);
    }
  });

  // 3. Mechanic accepts a service dispatch
  socket.on('accept-request', async ({ requestId, mechanicId }) => {
    console.log(`[Socket] Mechanic ${mechanicId} accepted request ${requestId}`);
    
    const requestDetails = activeRequests.get(requestId);
    if (requestDetails && requestDetails.mechanicId === mechanicId) {
      requestDetails.status = 'accepted';
      
      // Update DB
      await db.updateServiceRequestStatus(requestId, 'accepted');
      
      // Notify traveler
      const travelerSocketId = userSockets.get(requestDetails.travelerId);
      if (travelerSocketId) {
        io.to(travelerSocketId).emit('request-accepted', {
          requestId,
          status: 'accepted'
        });
      }
    }
  });

  // 4. Complete service request
  socket.on('complete-request', async ({ requestId }) => {
    console.log(`[Socket] Service Request ${requestId} completed.`);
    
    const requestDetails = activeRequests.get(requestId);
    if (requestDetails) {
      requestDetails.status = 'completed';
      
      // Update DB
      await db.updateServiceRequestStatus(requestId, 'completed');
      
      // Notify both parties
      const travelerSocketId = userSockets.get(requestDetails.travelerId);
      const mechanicSocketId = userSockets.get(requestDetails.mechanicId);
      
      if (travelerSocketId) io.to(travelerSocketId).emit('request-completed', { requestId });
      if (mechanicSocketId) io.to(mechanicSocketId).emit('request-completed', { requestId });
      
      // Remove from active tracking
      activeRequests.delete(requestId);
    }
  });

  // 5. Toggle Mechanic Online/Offline
  socket.on('toggle-online', async ({ mechanicId, onlineStatus }) => {
    console.log(`[Socket] Mechanic ${mechanicId} toggled online status to: ${onlineStatus}`);
    await db.updateMechanicStatus(mechanicId, onlineStatus);
  });

  // Clean up on disconnect
  socket.on('disconnect', () => {
    console.log(`[Socket] Client disconnected: ${socket.id}`);
    
    if (socket.userId) {
      userSockets.delete(socket.userId);
      console.log(`[Socket] Unregistered User ${socket.userId}`);
    }
  });
});

// Start the server only if run directly
if (require.main === module) {
  server.listen(PORT, '0.0.0.0', () => {
    console.log(`================================================================`);
    console.log(`🚀 Antigravity Mechanic Finder MVP server listening on port ${PORT}`);
    console.log(`📂 Serving simulation web dashboard at http://localhost:${PORT}`);
    console.log(`🔧 Running database in ${db.useRealDB ? 'POSTGRESQL (PostGIS)' : 'MOCK IN-MEMORY'} mode`);
    console.log(`================================================================`);
  });
}

module.exports = { app, server, io, userSockets, activeRequests };
