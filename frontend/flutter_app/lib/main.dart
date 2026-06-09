import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'screens/traveler_view.dart';
import 'screens/mechanic_view.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(MechanicFinderApp(prefs: prefs));
}

class MechanicFinderApp extends StatelessWidget {
  final SharedPreferences prefs;
  const MechanicFinderApp({super.key, required this.prefs});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Roadside Mechanic Finder',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        primaryColor: const Color(0xFF6C63FF),
        scaffoldBackgroundColor: const Color(0xFF0F0E17),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF6C63FF),
          secondary: Color(0xFFFF8906),
          background: Color(0xFF0F0E17),
          surface: Color(0xFF1F1D2C),
          onPrimary: Colors.white,
          onSecondary: Colors.white,
        ),
        cardTheme: CardTheme(
          color: const Color(0xFF1F1D2C),
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF1F1D2C),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.grey),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: Colors.grey.withOpacity(0.3)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFF6C63FF), width: 2),
          ),
        ),
        useMaterial3: true,
      ),
      home: HomeScreen(prefs: prefs),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final SharedPreferences prefs;
  const HomeScreen({super.key, required this.prefs});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? backendUrl;

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  void _loadConfig() {
    setState(() {
      backendUrl = widget.prefs.getString('backend_url');
    });
  }

  @override
  Widget build(BuildContext context) {
    if (backendUrl == null || backendUrl!.isEmpty) {
      return BackendConfigScreen(
        prefs: widget.prefs,
        onSaved: () {
          _loadConfig();
        },
      );
    }
    return RoleSelectorScreen(
      prefs: widget.prefs,
      backendUrl: backendUrl!,
      onConfigReset: () {
        _loadConfig();
      },
    );
  }
}

// ----------------------------------------------------
// SCREEN 1: CONFIGURATION SCREEN FOR BACKEND IP
// ----------------------------------------------------
class BackendConfigScreen extends StatefulWidget {
  final SharedPreferences prefs;
  final VoidCallback onSaved;

  const BackendConfigScreen({
    super.key,
    required this.prefs,
    required this.onSaved,
  });

  @override
  State<BackendConfigScreen> createState() => _BackendConfigScreenState();
}

class _BackendConfigScreenState extends State<BackendConfigScreen> {
  final TextEditingController _urlController = TextEditingController();
  bool _isLoading = false;
  String? _testResult;
  bool _testSuccess = false;

  @override
  void initState() {
    super.initState();
    // Pre-populate with typical default IP addresses
    _urlController.text = widget.prefs.getString('backend_url') ?? 'http://10.0.2.2:3000';
  }

  Future<void> _testConnection() async {
    final inputUrl = _urlController.text.trim();
    if (inputUrl.isEmpty) {
      setState(() {
        _testResult = 'Please enter a valid URL';
        _testSuccess = false;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _testResult = null;
    });

    try {
      final response = await http.get(
        Uri.parse('$inputUrl/api/debug-db'),
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        setState(() {
          _testSuccess = true;
          _testResult = 'Connection successful! Server verified.';
        });
      } else {
        setState(() {
          _testSuccess = false;
          _testResult = 'Server connected but returned status: ${response.statusCode}';
        });
      }
    } catch (e) {
      setState(() {
        _testSuccess = false;
        _testResult = 'Connection failed: ${e.toString()}\n\nTip: If testing on a physical phone, make sure it is on the same Wi-Fi network and use your PC\'s local IP address (e.g. http://192.168.x.x:3000). If using an emulator, http://10.0.2.2:3000 works.';
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _saveConfig() async {
    final inputUrl = _urlController.text.trim();
    if (inputUrl.isEmpty) return;

    await widget.prefs.setString('backend_url', inputUrl);
    widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.settings_ethernet_rounded,
                  size: 80,
                  color: Theme.of(context).primaryColor,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Backend Server Setup',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Configure the backend API URL before registering user/mechanic.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 32),
                TextField(
                  controller: _urlController,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Backend Connection URL',
                    hintText: 'http://192.168.1.5:3000',
                    prefixIcon: Icon(Icons.link),
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _isLoading ? null : _testConnection,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    side: BorderSide(color: Theme.of(context).primaryColor, width: 2),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Test Server Connection', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _saveConfig,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: Theme.of(context).primaryColor,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text(
                    'Save and Proceed',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
                  ),
                ),
                if (_testResult != null) ...[
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _testSuccess
                          ? Colors.green.withOpacity(0.1)
                          : Colors.red.withOpacity(0.1),
                      border: Border.all(
                        color: _testSuccess ? Colors.green : Colors.red,
                        width: 1.5,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _testResult!,
                      style: TextStyle(
                        fontSize: 14,
                        color: _testSuccess ? Colors.greenAccent : Colors.redAccent,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------
// SCREEN 2: ROLE SELECTOR & REGISTRATION HANDLER
// ----------------------------------------------------
class RoleSelectorScreen extends StatefulWidget {
  final SharedPreferences prefs;
  final String backendUrl;
  final VoidCallback onConfigReset;

  const RoleSelectorScreen({
    super.key,
    required this.prefs,
    required this.backendUrl,
    required this.onConfigReset,
  });

  @override
  State<RoleSelectorScreen> createState() => _RoleSelectorScreenState();
}

class _RoleSelectorScreenState extends State<RoleSelectorScreen> {
  // Profiles state
  String? travelerId;
  String? travelerName;
  String? travelerPhone;

  String? mechanicId;
  String? mechanicName;
  String? mechanicPhone;
  String? mechanicSpecialty;

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  void _loadProfiles() {
    setState(() {
      travelerId = widget.prefs.getString('traveler_id');
      travelerName = widget.prefs.getString('traveler_name');
      travelerPhone = widget.prefs.getString('traveler_phone');

      mechanicId = widget.prefs.getString('mechanic_id');
      mechanicName = widget.prefs.getString('mechanic_name');
      mechanicPhone = widget.prefs.getString('mechanic_phone');
      mechanicSpecialty = widget.prefs.getString('mechanic_specialty');
    });
  }

  Future<void> _resetTravelerProfile() async {
    await widget.prefs.remove('traveler_id');
    await widget.prefs.remove('traveler_name');
    await widget.prefs.remove('traveler_phone');
    _loadProfiles();
  }

  Future<void> _resetMechanicProfile() async {
    await widget.prefs.remove('mechanic_id');
    await widget.prefs.remove('mechanic_name');
    await widget.prefs.remove('mechanic_phone');
    await widget.prefs.remove('mechanic_specialty');
    _loadProfiles();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Roadside Rescue'),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Configure Backend Server IP',
            onPressed: () async {
              await widget.prefs.remove('backend_url');
              widget.onConfigReset();
            },
          )
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Connected to:',
                style: TextStyle(color: Colors.grey.shade400, fontSize: 13),
              ),
              Text(
                widget.backendUrl,
                style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blueAccent),
              ),
              const SizedBox(height: 24),
              const Text(
                'Choose Your Role',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Select "Traveler" if you need rescue, or "Mechanic" if you respond to emergencies.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, fontSize: 14),
              ),
              const SizedBox(height: 32),
              
              // TRAVELER SECTION
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(
                          Icons.directions_car_filled_outlined,
                          size: 48,
                          color: Color(0xFF6C63FF),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'I Need Emergency Help',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        if (travelerId != null) ...[
                          Text(
                            'Registered as: $travelerName ($travelerPhone)',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.greenAccent, fontSize: 13),
                          ),
                          const Spacer(),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => TravelerView(
                                    travelerId: travelerId!,
                                    backendUrl: widget.backendUrl,
                                  ),
                                ),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF6C63FF),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('Open Rescue Dashboard', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          ),
                          TextButton(
                            onPressed: _resetTravelerProfile,
                            child: const Text('Change/Logout Profile', style: TextStyle(color: Colors.redAccent, fontSize: 12)),
                          )
                        ] else ...[
                          const Text(
                            'No registered traveler profile found.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey, fontSize: 13),
                          ),
                          const Spacer(),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => TravelerRegisterScreen(
                                    prefs: widget.prefs,
                                    backendUrl: widget.backendUrl,
                                    onRegistered: _loadProfiles,
                                  ),
                                ),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF6C63FF),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('Register & Request Rescue', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          ),
                        ]
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // MECHANIC SECTION
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(
                          Icons.handyman_outlined,
                          size: 48,
                          color: Color(0xFFFF8906),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'I am a Mechanic (Online/Offline)',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        if (mechanicId != null) ...[
                          Text(
                            'Registered: $mechanicName\nSpecialty: ${mechanicSpecialty!.toUpperCase()}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.greenAccent, fontSize: 13),
                          ),
                          const Spacer(),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => MechanicView(
                                    mechanicId: mechanicId!,
                                    backendUrl: widget.backendUrl,
                                  ),
                                ),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFFF8906),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('Open Dispatch Board', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          ),
                          TextButton(
                            onPressed: _resetMechanicProfile,
                            child: const Text('Change/Logout Profile', style: TextStyle(color: Colors.redAccent, fontSize: 12)),
                          )
                        ] else ...[
                          const Text(
                            'No registered mechanic profile found.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey, fontSize: 13),
                          ),
                          const Spacer(),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => MechanicRegisterScreen(
                                    prefs: widget.prefs,
                                    backendUrl: widget.backendUrl,
                                    onRegistered: _loadProfiles,
                                  ),
                                ),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFFF8906),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('Register Specialty & Go Online', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          ),
                        ]
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------
// SCREEN 3: TRAVELER REGISTRATION SCREEN
// ----------------------------------------------------
class TravelerRegisterScreen extends StatefulWidget {
  final SharedPreferences prefs;
  final String backendUrl;
  final VoidCallback onRegistered;

  const TravelerRegisterScreen({
    super.key,
    required this.prefs,
    required this.backendUrl,
    required this.onRegistered,
  });

  @override
  State<TravelerRegisterScreen> createState() => _TravelerRegisterScreenState();
}

class _TravelerRegisterScreenState extends State<TravelerRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  bool _isLoading = false;

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      // Get location for registration
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 5),
        );
      } catch (_) {
        // Safe fallback coordinates (Saharanpur)
        position = Position(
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
      }

      final response = await http.post(
        Uri.parse('${widget.backendUrl}/api/register/traveler'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': _nameController.text.trim(),
          'phone': _phoneController.text.trim(),
          'latitude': position.latitude,
          'longitude': position.longitude,
        }),
      );

      final result = jsonDecode(response.body);

      if (response.statusCode == 201 && result['success'] == true) {
        final traveler = result['traveler'];
        final id = traveler['id'];

        await widget.prefs.setString('traveler_id', id);
        await widget.prefs.setString('traveler_name', traveler['name']);
        await widget.prefs.setString('traveler_phone', traveler['phone']);

        widget.onRegistered();
        if (mounted) {
          Navigator.pop(context); // Return to role selector
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => TravelerView(
                travelerId: id,
                backendUrl: widget.backendUrl,
              ),
            ),
          );
        }
      } else {
        _showError(result['message'] ?? 'Registration failed.');
      }
    } catch (e) {
      _showError('Connection error: Make sure the server is online.\n${e.toString()}');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.redAccent),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Traveler Registration')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 16),
                const Text(
                  'Traveler Emergency Profile',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Please fill in your details to dynamically register onto the rescue grid. This connects you to nearby responders.',
                  style: TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 32),
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Full Name',
                    prefixIcon: Icon(Icons.person),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return 'Enter your name';
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Mobile Number',
                    prefixIcon: Icon(Icons.phone),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return 'Enter your phone number';
                    return null;
                  },
                ),
                const SizedBox(height: 32),
                ElevatedButton(
                  onPressed: _isLoading ? null : _register,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF6C63FF),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text(
                          'Register Profile',
                          style: TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                )
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ----------------------------------------------------
// SCREEN 4: MECHANIC REGISTRATION SCREEN
// ----------------------------------------------------
class MechanicRegisterScreen extends StatefulWidget {
  final SharedPreferences prefs;
  final String backendUrl;
  final VoidCallback onRegistered;

  const MechanicRegisterScreen({
    super.key,
    required this.prefs,
    required this.backendUrl,
    required this.onRegistered,
  });

  @override
  State<MechanicRegisterScreen> createState() => _MechanicRegisterScreenState();
}

class _MechanicRegisterScreenState extends State<MechanicRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  String _specialty = 'car';
  bool _isLoading = false;

  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      // Get location for registration
      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.medium,
          timeLimit: const Duration(seconds: 5),
        );
      } catch (_) {
        position = Position(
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
      }

      final response = await http.post(
        Uri.parse('${widget.backendUrl}/api/register/mechanic'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': _nameController.text.trim(),
          'phone': _phoneController.text.trim(),
          'vehicleTypeSpecialty': _specialty,
          'latitude': position.latitude,
          'longitude': position.longitude,
        }),
      );

      final result = jsonDecode(response.body);

      if (response.statusCode == 201 && result['success'] == true) {
        final mechanic = result['mechanic'];
        final id = mechanic['id'];

        await widget.prefs.setString('mechanic_id', id);
        await widget.prefs.setString('mechanic_name', mechanic['name']);
        await widget.prefs.setString('mechanic_phone', mechanic['phone']);
        await widget.prefs.setString('mechanic_specialty', mechanic['vehicle_type_specialty']);

        widget.onRegistered();
        if (mounted) {
          Navigator.pop(context); // Return to role selector
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => MechanicView(
                mechanicId: id,
                backendUrl: widget.backendUrl,
              ),
            ),
          );
        }
      } else {
        _showError(result['message'] ?? 'Registration failed.');
      }
    } catch (e) {
      _showError('Connection error: Make sure the server is online.\n${e.toString()}');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: Colors.redAccent),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mechanic Registration')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 16),
                const Text(
                  'Responder Registration Profile',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Fill in details to set up your mobile rescue account. STRANDED DRIVERS within a 10km radius will request your aid.',
                  style: TextStyle(color: Colors.grey),
                ),
                const SizedBox(height: 32),
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Name or Service Center Name',
                    prefixIcon: Icon(Icons.build),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return 'Enter your name';
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Contact Number',
                    prefixIcon: Icon(Icons.phone),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) return 'Enter your phone number';
                    return null;
                  },
                ),
                const SizedBox(height: 20),
                DropdownButtonFormField<String>(
                  value: _specialty,
                  decoration: const InputDecoration(
                    labelText: 'Service Specialty',
                    prefixIcon: Icon(Icons.category),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'car', child: Text('Car Diagnostics & Repairs')),
                    DropdownMenuItem(value: 'bike', child: Text('Motorcycle & Bike Repairs')),
                    DropdownMenuItem(value: 'truck', child: Text('Heavy Duty Truck Services')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _specialty = val);
                    }
                  },
                ),
                const SizedBox(height: 32),
                ElevatedButton(
                  onPressed: _isLoading ? null : _register,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFF8906),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text(
                          'Register Profile',
                          style: TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                )
              ],
            ),
          ),
        ),
      ),
    );
  }
}
