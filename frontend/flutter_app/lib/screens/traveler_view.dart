import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class TravelerView extends StatefulWidget {
  final String travelerId;
  final String backendUrl;
  const TravelerView({super.key, required this.travelerId, required this.backendUrl});

  @override
  State<TravelerView> createState() => _TravelerViewState();
}

class _TravelerViewState extends State<TravelerView> {
  // Config
  late final String backendUrl;
  late io.Socket socket;

  // State
  Position? currentPosition;
  String selectedVehicleType = 'car';
  bool isSearching = false;
  Map<String, dynamic>? matchedMechanic;
  LatLng? mechanicLocation;
  String statusMessage = 'Detecting current GPS location...';
  String activeRequestId = '';

  final MapController mapController = MapController();

  @override
  void initState() {
    super.initState();
    backendUrl = widget.backendUrl;
    _determinePosition();
    _initSocket();
  }

  // 1. Geolocator: Detect current location
  Future<void> _determinePosition() async {
    bool serviceEnabled;
    LocationPermission permission;

    try {
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() => statusMessage = 'Location services disabled. Using default: San Francisco.');
        _useFallbackLocation();
        return;
      }

      permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          setState(() => statusMessage = 'Location permissions denied. Using default: San Francisco.');
          _useFallbackLocation();
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        setState(() => statusMessage = 'Location permissions permanently denied. Using default: San Francisco.');
        _useFallbackLocation();
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high
      );
      setState(() {
        currentPosition = position;
        statusMessage = 'GPS location locked. Select vehicle type & request rescue.';
      });
      
      // Send location update to backend
      _updateLocationOnBackend(position.latitude, position.longitude);

    } catch (e) {
      setState(() => statusMessage = 'Error getting GPS. Using default: San Francisco.');
      _useFallbackLocation();
    }
  }

  void _useFallbackLocation() {
    // Default location: Saharanpur, India (29.9640, 77.5460)
    setState(() {
      currentPosition = Position(
        latitude: 29.9640,
        longitude: 77.5460,
        timestamp: DateTime.now(),
        accuracy: 0.0,
        altitude: 0.0,
        heading: 0.0,
        speed: 0.0,
        speedAccuracy: 0.0,
        altitudeAccuracy: 0.0,
        headingAccuracy: 0.0,
      );
    });
    _updateLocationOnBackend(29.9640, 77.5460);
  }

  // 2. Initialize Socket.io connection
  void _initSocket() {
    socket = io.io(backendUrl, io.OptionBuilder()
      .setTransports(['websocket'])
      .disableAutoConnect()
      .build()
    );

    socket.connect();

    socket.onConnect((_) {
      print('Socket.io connected: ${socket.id}');
      socket.emit('join-session', {
        'userId': widget.travelerId,
        'role': 'traveler'
      });
    });

    // Handle Real-time matching confirmation from server
    socket.on('mechanic-matched', (data) {
      setState(() {
        isSearching = false;
        matchedMechanic = data['mechanic'];
        activeRequestId = data['requestId'];
        mechanicLocation = LatLng(
          data['mechanic']['latitude'],
          data['mechanic']['longitude']
        );
        statusMessage = 'Matched! Mechanic ${data['mechanic']['name']} is responding...';
      });
      _moveMapToMatch();
    });

    // Handle Mechanic live location update
    socket.on('mechanic-location-update', (data) {
      if (data['requestId'] == activeRequestId) {
        setState(() {
          mechanicLocation = LatLng(data['latitude'], data['longitude']);
          statusMessage = 'Incoming mechanic is sharing location...';
        });
      }
    });

    // Handle service request acceptance
    socket.on('request-accepted', (data) {
      if (data['requestId'] == activeRequestId) {
        setState(() {
          statusMessage = 'Request accepted! Mechanic is en route.';
        });
      }
    });

    // Handle service completion
    socket.on('request-completed', (data) {
      if (data['requestId'] == activeRequestId) {
        setState(() {
          statusMessage = 'Help has arrived! Service completed successfully.';
          matchedMechanic = null;
          mechanicLocation = null;
          activeRequestId = '';
        });
        
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Rescue Completed! Drive safe.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    });
  }

  void _updateLocationOnBackend(double latitude, double longitude) {
    if (socket.connected) {
      socket.emit('update-location', {
        'userId': widget.travelerId,
        'role': 'traveler',
        'latitude': latitude,
        'longitude': longitude
      });
    }
  }

  // Move map viewport to fit both traveler and mechanic
  void _moveMapToMatch() {
    if (currentPosition != null && mechanicLocation != null) {
      final double centerLat = (currentPosition!.latitude + mechanicLocation!.latitude) / 2;
      final double centerLng = (currentPosition!.longitude + mechanicLocation!.longitude) / 2;
      mapController.move(LatLng(centerLat, centerLng), 14.0);
    }
  }

  // 3. One-Tap API Request Trigger
  Future<void> _requestRescue() async {
    if (currentPosition == null) return;

    setState(() {
      isSearching = true;
      matchedMechanic = null;
      mechanicLocation = null;
      statusMessage = 'Contacting rescue network...';
    });

    try {
      final response = await http.post(
        Uri.parse('$backendUrl/api/request-help'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'travelerId': widget.travelerId,
          'vehicleType': selectedVehicleType,
          'latitude': currentPosition!.latitude,
          'longitude': currentPosition!.longitude,
        }),
      );

      final result = jsonDecode(response.body);

      if (response.statusCode == 200) {
        setState(() {
          activeRequestId = result['request']['id'];
          matchedMechanic = result['mechanic'];
          mechanicLocation = LatLng(
            result['mechanic']['latitude'],
            result['mechanic']['longitude']
          );
          statusMessage = 'Rescue dispatch accepted by ${result['mechanic']['name']}.';
        });
      } else {
        setState(() {
          isSearching = false;
          statusMessage = result['message'] ?? 'No mechanic found within 10km.';
        });
      }
    } catch (e) {
      setState(() {
        isSearching = false;
        statusMessage = 'Network Error requesting rescue. Ensure backend is running.';
      });
    }
  }

  @override
  void dispose() {
    socket.disconnect();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final travelerLatLng = currentPosition != null
        ? LatLng(currentPosition!.latitude, currentPosition!.longitude)
        : const LatLng(29.9640, 77.5460);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Traveler Emergency Panel'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Stack(
        children: [
          // FlutterMap display
          FlutterMap(
            mapController: mapController,
            options: MapOptions(
              initialCenter: travelerLatLng,
              initialZoom: 14.0,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png',
                subdomains: const ['a', 'b', 'c', 'd'],
              ),
              MarkerLayer(
                markers: [
                  // Traveler Location Marker (Blue Dot)
                  Marker(
                    point: travelerLatLng,
                    width: 40,
                    height: 40,
                    child: const Tooltip(
                      message: 'Stranded Traveler (You)',
                      child: Icon(
                        Icons.my_location,
                        color: Colors.blue,
                        size: 32,
                      ),
                    ),
                  ),
                  // Mechanic Location Marker (Orange Wrench)
                  if (mechanicLocation != null)
                    Marker(
                      point: mechanicLocation!,
                      width: 45,
                      height: 45,
                      child: const Tooltip(
                        message: 'Incoming Mechanic',
                        child: Icon(
                          Icons.handyman,
                          color: Color(0xFFFF8906),
                          size: 36,
                        ),
                      ),
                    ),
                ],
              ),
              if (mechanicLocation != null)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: [travelerLatLng, mechanicLocation!],
                      color: const Color(0xFFFF8906),
                      strokeWidth: 4.0,
                      isDotted: true,
                    ),
                  ],
                ),
            ],
          ),

          // Top Info Status Bar
          Positioned(
            top: 16,
            left: 16,
            right: 16,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Status Room',
                            style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF6C63FF)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            statusMessage,
                            style: const TextStyle(fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                    if (isSearching)
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                  ],
                ),
              ),
            ),
          ),

          // Bottom Control Panel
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
                    if (matchedMechanic == null) ...[
                      const Text(
                        'Select Vehicle Type:',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildVehicleOption('car', Icons.directions_car_outlined),
                          _buildVehicleOption('bike', Icons.two_wheeler_outlined),
                          _buildVehicleOption('truck', Icons.local_shipping_outlined),
                        ],
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed: isSearching ? null : _requestRescue,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.redAccent,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text(
                          '🚨 ONE-TAP HELP RESCUE',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                      ),
                    ] else ...[
                      // Matched Mechanic details
                      const Text(
                        'Rescue Dispatched!',
                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green, fontSize: 18),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Mechanic Name: ${matchedMechanic!['name']}',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                      ),
                      Text(
                        'Contact Phone: ${matchedMechanic!['phone']}',
                        style: const TextStyle(fontSize: 14, color: Colors.grey),
                      ),
                      const Divider(height: 24),
                      ElevatedButton(
                        onPressed: () {
                          // Allow resetting search/booking
                          setState(() {
                            matchedMechanic = null;
                            mechanicLocation = null;
                            activeRequestId = '';
                            statusMessage = 'Request cancelled by traveler.';
                          });
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Colors.grey),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        child: const Text('Cancel Request'),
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

  Widget _buildVehicleOption(String type, IconData icon) {
    final isSelected = selectedVehicleType == type;
    return GestureDetector(
      onTap: () {
        if (!isSearching) {
          setState(() {
            selectedVehicleType = type;
          });
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF6C63FF).withOpacity(0.2) : Colors.transparent,
          border: Border.all(
            color: isSelected ? const Color(0xFF6C63FF) : Colors.grey.withOpacity(0.3),
            width: 2,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, size: 36, color: isSelected ? const Color(0xFF6C63FF) : Colors.grey),
            const SizedBox(height: 4),
            Text(
              type.toUpperCase(),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isSelected ? const Color(0xFF6C63FF) : Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
