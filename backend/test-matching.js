const http = require('http');
const ioClient = require('socket.io-client');
const assert = require('assert');
const { server, activeRequests } = require('./server');
const db = require('./db');

const TEST_PORT = 4000;
const BASE_URL = `http://localhost:${TEST_PORT}`;

// Test IDs matching seed data
const TRAVELER_ID = '11111111-1111-1111-1111-111111111111';
const MECHANIC_ID = 'a1111111-1111-1111-1111-111111111111';
const FAR_MECHANIC_ID = 'a5555555-5555-5555-5555-555555555555';

let serverInstance;
let travelerSocket;
let mechanicSocket;

// Helper to run delays
const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function runTests() {
  console.log('====================================================');
  console.log('🧪 STARTING AUTOMATED INTEGRATION TESTS (QA AGENT)   ');
  console.log('====================================================');

  try {
    // 1. Start Server on test port
    await new Promise((resolve) => {
      serverInstance = server.listen(TEST_PORT, () => {
        console.log(`[Test Server] Running on port ${TEST_PORT}`);
        resolve();
      });
    });

    // 2. Initialize WebSocket Clients
    travelerSocket = ioClient(`http://localhost:${TEST_PORT}`);
    mechanicSocket = ioClient(`http://localhost:${TEST_PORT}`);

    // Wait for connections
    await new Promise((resolve) => {
      let connections = 0;
      const check = () => {
        connections++;
        if (connections === 2) resolve();
      };
      travelerSocket.on('connect', check);
      mechanicSocket.on('connect', check);
    });
    console.log('✅ WebSocket clients connected to test server.');

    // Join sessions
    travelerSocket.emit('join-session', { userId: TRAVELER_ID, role: 'traveler' });
    mechanicSocket.emit('join-session', { userId: MECHANIC_ID, role: 'mechanic' });
    await sleep(200);

    // ==========================================
    // TEST 1: Offline Mechanic Matching Fail
    // ==========================================
    console.log('\n▶️ Test 1: Verification of matching logic when nearest mechanics are offline...');
    await db.updateMechanicStatus(MECHANIC_ID, false); // Make nearby mechanic offline
    await db.updateMechanicStatus('a2222222-2222-2222-2222-222222222222', false); // Make second nearby mechanic offline

    let response = await fetch(`${BASE_URL}/api/request-help`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        travelerId: TRAVELER_ID,
        vehicleType: 'car',
        latitude: 37.7749,
        longitude: -122.4194
      })
    });

    assert.strictEqual(response.status, 404, 'Response should be 404 since nearest mechanic is offline.');
    const resultFail = await response.json();
    assert.strictEqual(resultFail.success, false);
    console.log('👍 Test 1 Passed: Correctly failed to match offline mechanic.');

    // ==========================================
    // TEST 2: Specialty Mismatch Matching Fail
    // ==========================================
    console.log('\n▶️ Test 2: Verification of matching logic when specialty does not match...');
    await db.updateMechanicStatus(MECHANIC_ID, true); // Go back online
    await db.updateMechanicStatus('a2222222-2222-2222-2222-222222222222', true); // Go back online

    response = await fetch(`${BASE_URL}/api/request-help`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        travelerId: TRAVELER_ID,
        vehicleType: 'truck', // Specialty is 'car', this should fail
        latitude: 37.7749,
        longitude: -122.4194
      })
    });

    assert.strictEqual(response.status, 404, 'Response should be 404 since specialty mismatch.');
    console.log('👍 Test 2 Passed: Correctly failed to match on specialty mismatch.');

    // ==========================================
    // TEST 3: Successful Matching
    // ==========================================
    console.log('\n▶️ Test 3: Verification of successful matching for online, near mechanic...');
    
    // Set up web socket listeners to capture events
    let travelerReceivedMatch = false;
    let mechanicReceivedDispatch = false;
    let matchedData = null;
    let dispatchData = null;

    travelerSocket.on('mechanic-matched', (data) => {
      travelerReceivedMatch = true;
      matchedData = data;
    });

    mechanicSocket.on('new-service-dispatch', (data) => {
      mechanicReceivedDispatch = true;
      dispatchData = data;
    });

    response = await fetch(`${BASE_URL}/api/request-help`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        travelerId: TRAVELER_ID,
        vehicleType: 'car',
        latitude: 37.7749,
        longitude: -122.4194
      })
    });

    assert.strictEqual(response.status, 200, 'Match should succeed.');
    const resultSuccess = await response.json();
    assert.strictEqual(resultSuccess.success, true);
    assert.strictEqual(resultSuccess.mechanic.id, MECHANIC_ID, 'Should match nearby mechanic.');

    await sleep(200); // Wait for web socket events to transmit

    assert.ok(travelerReceivedMatch, 'Traveler should receive a websocket notification.');
    assert.ok(mechanicReceivedDispatch, 'Mechanic should receive a dispatch notification.');
    assert.strictEqual(matchedData.mechanic.id, MECHANIC_ID);
    assert.strictEqual(dispatchData.requestId, resultSuccess.request.id);
    
    const activeReqId = resultSuccess.request.id;
    console.log(`👍 Test 3 Passed: Successfully matched mechanic and dispatched via Sockets. ReqID: ${activeReqId}`);

    // ==========================================
    // TEST 4: Real-time Location Updates (GPS Stream)
    // ==========================================
    console.log('\n▶️ Test 4: Simulating GPS pings and verifying real-time tracking updates...');
    
    let travelerReceivedGPS = false;
    let gpsCoordsReceived = null;

    travelerSocket.on('mechanic-location-update', (data) => {
      travelerReceivedGPS = true;
      gpsCoordsReceived = data;
    });

    // Accept request
    mechanicSocket.emit('accept-request', { requestId: activeReqId, mechanicId: MECHANIC_ID });
    await sleep(100);

    // Simulate GPS coordinates update (Mechanic driving closer)
    const newLat = 37.7715;
    const newLng = -122.4110;
    
    mechanicSocket.emit('update-location', {
      userId: MECHANIC_ID,
      role: 'mechanic',
      latitude: newLat,
      longitude: newLng
    });

    await sleep(200);

    assert.ok(travelerReceivedGPS, 'Traveler should receive live location broadcast.');
    assert.strictEqual(gpsCoordsReceived.latitude, newLat);
    assert.strictEqual(gpsCoordsReceived.longitude, newLng);
    console.log(`👍 Test 4 Passed: GPS locations successfully streamed to traveler: (${gpsCoordsReceived.latitude}, ${gpsCoordsReceived.longitude})`);

    // ==========================================
    // TEST 5: Complete Service Request
    // ==========================================
    console.log('\n▶️ Test 5: Verifying completion workflow...');

    let travelerReceivedCompletion = false;
    let mechanicReceivedCompletion = false;

    travelerSocket.on('request-completed', () => {
      travelerReceivedCompletion = true;
    });

    mechanicSocket.on('request-completed', () => {
      mechanicReceivedCompletion = true;
    });

    mechanicSocket.emit('complete-request', { requestId: activeReqId });
    await sleep(200);

    assert.ok(travelerReceivedCompletion, 'Traveler should receive completion alert.');
    assert.ok(mechanicReceivedCompletion, 'Mechanic should receive completion alert.');
    assert.ok(!activeRequests.has(activeReqId), 'Request should be removed from active requests memory.');
    console.log('👍 Test 5 Passed: Workflow completed and sockets cleaned up successfully.');

    console.log('\n====================================================');
    console.log('🎉 ALL INTEGRATION TESTS PASSED SUCCESSFULLY!       ');
    console.log('====================================================');
    cleanup(0);

  } catch (error) {
    console.error('\n❌ INTEGRATION TEST FAILED:', error);
    cleanup(1);
  }
}

function cleanup(exitCode) {
  if (travelerSocket) travelerSocket.disconnect();
  if (mechanicSocket) mechanicSocket.disconnect();
  if (serverInstance) {
    serverInstance.close(() => {
      process.exit(exitCode);
    });
  } else {
    process.exit(exitCode);
  }
}

runTests();
