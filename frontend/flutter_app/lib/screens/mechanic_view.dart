import 'dart:async';
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class MechanicView extends StatefulWidget {
  final String mechanicId;
  final String backendUrl;
  const MechanicView({super.key, required this.mechanicId, required this.backendUrl});

  @override
  State<MechanicView> createState() => _MechanicViewState();
}

class _MechanicViewState extends State<MechanicView> {
  // Config
  late final String backendUrl;
  late io.Socket socket;

  // State
  bool isOnline = false;
  Position? currentPosition;
  Map<String, dynamic>? activeDispatch; // Info about active request
  LatLng? travelerLocation;
  String statusMessage = 'Set status to Online to receive jobs.';
  StreamSubscription<Position>? positionStreamSubscription;

  final MapController mapController = MapController();

  @override
  void initState() {
    super.initState();
    backendUrl = widget.backendUrl;
    _initSocket();
    _checkLocationPermissions();
  }

  // 1. Initialize Sockets
  void _initSocket() {
    socket = io.io(backendUrl, io.OptionBuilder()
      .setTransports(['websocket'])
      .disableAutoConnect()
      .build()
    );

    socket.connect();

    socket.onConnect((_) {
      print('Socket.io connected (Mechanic): ${socket.id}');
      socket.emit('join-session', {
        'userId': widget.mechanicId,
        'role': 'mechanic'
      });
      // Synchronize online state with server
      socket.emit('toggle-online', {
        'mechanicId': widget.mechanicId,
        'onlineStatus': isOnline
      });
    });

    // Handle Incoming Rescue Jobs
    socket.on('new-service-dispatch', (data) {
      setState(() {
        activeDispatch = data;
        travelerLocation = LatLng(
          data['pickupLocation']['latitude'],
          data['pickupLocation']['longitude']
        );
        statusMessage = '🚨 EMERGENCY REQUEST ASSIGNED! Accept the rescue.';
      });
      _moveMapToTraveler();
    });

    // Handle Job Completion Confirmation
    socket.on('request-completed', (_) {
      setState(() {
        activeDispatch = null;
        travelerLocation = null;
        statusMessage = 'Job completed! Waiting for next dispatch...';
      });
    });
  }

  // Check and setup location services
  Future<void> _checkLocationPermissions() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    // Get current position
    final position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high
    );
    setState(() {
      currentPosition = position;
    });
  }

  // 2. Stream GPS location to backend
  void _startLocationStreaming() {
    positionStreamSubscription = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10, // Update every 10 meters
      )
    ).listen((Position position) {
      setState(() {
        currentPosition = position;
      });
      if (isOnline) {
        socket.emit('update-location', {
          'userId': widget.mechanicId,
          'role': 'mechanic',
          'latitude': position.latitude,
          'longitude': position.longitude
        });
      }
    });
  }

  void _stopLocationStreaming() {
    positionStreamSubscription?.cancel();
    positionStreamSubscription = null;
  }

  // Toggle online/offline status
  void _toggleOnlineStatus(bool value) {
    setState(() {
      isOnline = value;
      if (isOnline) {
        statusMessage = 'Online. Waiting for stranded travelers...';
        _startLocationStreaming();
      } else {
        statusMessage = 'Offline. Go online to receive rescues.';
        _stopLocationStreaming();
        activeDispatch = null;
        travelerLocation = null;
      }
    });

    socket.emit('toggle-online', {
      'mechanicId': widget.mechanicId,
      'onlineStatus': isOnline
    });
  }

  // Accept the Rescue Dispatch
  void _acceptDispatch() {
    if (activeDispatch != null) {
      socket.emit('accept-request', {
        'requestId': activeDispatch!['requestId'],
        'mechanicId': widget.mechanicId
      });
      setState(() {
        statusMessage = 'Rescue Accepted. Driving to stranded traveler...';
      });
    }
  }

  // Complete the Rescue Dispatch
  void _completeRescue() {
    if (activeDispatch != null) {
      socket.emit('complete-request', {
        'requestId': activeDispatch!['requestId']
      });
      setState(() {
        activeDispatch = null;
        travelerLocation = null;
        statusMessage = 'Success! Rescue completed. Waiting for next alert...';
      });
    }
  }

  void _moveMapToTraveler() {
    if (travelerLocation != null) {
      mapController.move(travelerLocation!, 15.0);
    }
  }

  @override
  void dispose() {
    _stopLocationStreaming();
    socket.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Fallback SF coordinates if GPS not resolved
    final mechanicLatLng = currentPosition != null
        ? LatLng(currentPosition!.latitude, currentPosition!.longitude)
        : const LatLng(29.9640, 77.5460);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mechanic Responder Panel'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Stack(
        children: [
          // Map Display
          FlutterMap(
            mapController: mapController,
            options: MapOptions(
              initialCenter: mechanicLatLng,
              initialZoom: 14.0,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png',
                subdomains: const ['a', 'b', 'c', 'd'],
              ),
              MarkerLayer(
                markers: [
                  // Mechanic Marker (Orange Wrench)
                  Marker(
                    point: mechanicLatLng,
                    width: 45,
                    height: 45,
                    child: Tooltip(
                      message: 'Your Location (${isOnline ? 'Online' : 'Offline'})',
                      child: Icon(
                        Icons.handyman,
                        color: isOnline ? const Color(0xFFFF8906) : Colors.grey,
                        size: 36,
                      ),
                    ),
                  ),
                  // Stranded Traveler Marker (Red Alert)
                  if (travelerLocation != null)
                    Marker(
                      point: travelerLocation!,
                      width: 45,
                      height: 45,
                      child: const Tooltip(
                        message: 'Stranded Traveler',
                        child: Icon(
                          Icons.warning_amber_rounded,
                          color: Colors.redAccent,
                          size: 38,
                        ),
                      ),
                    ),
                ],
              ),
              if (travelerLocation != null)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: [mechanicLatLng, travelerLocation!],
                      color: const Color(0xFF6C63FF),
                      strokeWidth: 4.0,
                    ),
                  ],
                ),
            ],
          ),

          // Top Online/Offline Status Control
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isOnline ? 'ONLINE RESPONDER' : 'OFFLINE',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: isOnline ? const Color(0xFFFF8906) : Colors.grey,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isOnline ? 'Streaming GPS and accepting jobs' : 'Tap switch to go online',
                          style: const TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                    Switch(
                      value: isOnline,
                      onChanged: _toggleOnlineStatus,
                      activeColor: const Color(0xFFFF8906),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom Job details and alerts card
          Positioned(
            bottom: 16,
            left: 16,
            right: 16,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Rescue Feed',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.grey.shade400,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      statusMessage,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    if (activeDispatch != null) ...[
                      const Divider(height: 24),
                      Text('Assigned Traveler ID: ${activeDispatch!['travelerId']}'),
                      Text('Required Specialty: ${activeDispatch!['vehicleType'].toString().toUpperCase()}'),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _acceptDispatch,
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: Colors.green, width: 2),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              child: const Text('Accept Rescue', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: _completeRescue,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF6C63FF),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              child: const Text('Rescue Complete', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ],
                      ),
                    ]
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
