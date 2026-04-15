import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_mjpeg/flutter_mjpeg.dart';
import 'package:http/http.dart' as http;
import 'ai_service.dart';

import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';

final aiService = AIService();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    debugPrint("✅ Firebase initialized successfully!");
  } catch (e) {
    debugPrint("❌ Failed to initialize Firebase: $e");
  }

  await aiService.loadModel();
  runApp(const GardenGuardianApp());
}

class GardenGuardianApp extends StatelessWidget {
  const GardenGuardianApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Garden Guardian',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const MainNavigationScreen(),
    );
  }
}

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentPageIndex = 1;
  bool _isAutoSprinklerEnabled = true;

  // --- NEW LIVE UI VARIABLES ---
  int _catsDetectedCount = 0;
  List<Map<String, dynamic>> _liveLogs = [];
  // -----------------------------

  Timer? _analysisTimer;
  bool _isProcessing = false;
  final String snapUrl = "http://172.20.10.5/capture";

  @override
  void initState() {
    super.initState();

    // --- LISTEN TO THE AI MESSENGER ---
    aiService.onCatDetected = (confidence) {
      if (mounted) {
        setState(() {
          // 1. Increase the count!
          _catsDetectedCount++;

          // 2. Add a new log to the top of the list!
          String timeNow = "${DateTime.now().hour}:${DateTime.now().minute.toString().padLeft(2, '0')}";

          _liveLogs.insert(0, {
            "type": "detection",
            "title": "Cat Detected! (${(confidence * 100).toStringAsFixed(0)}% confidence)",
            "time": "Today at $timeNow",
            "icon": Icons.pest_control_rodent,
            "color": Colors.orange
          });
        });
      }
    };
    // ---------------------------------------

    _startAILoop();
  }

  void _startAILoop() {
    _analysisTimer = Timer.periodic(const Duration(seconds: 2), (timer) {
      _analyzeCurrentFrame();
    });
  }

  Future<void> _analyzeCurrentFrame() async {
    // ✅ CRITICAL LOGIC: Stop analyzing if the user turned the system off in settings!
    if (!_isAutoSprinklerEnabled) return;

    if (_isProcessing) return;
    _isProcessing = true;

    try {
      final response = await http.get(Uri.parse(snapUrl)).timeout(const Duration(seconds: 5));
      if (response.statusCode == 200) {
        await aiService.detectCat(response.bodyBytes);
      }
    } catch (e) {
      // debugPrint("Waiting for camera frame... ($e)");
    } finally {
      _isProcessing = false;
    }
  }

  @override
  void dispose() {
    _analysisTimer?.cancel();
    super.dispose();
  }

  void _toggleAutoSprinkler(bool value) {
    setState(() {
      _isAutoSprinklerEnabled = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = [
      HomeTab(catCount: _catsDetectedCount),
      HubTab(isAutoSprinklerEnabled: _isAutoSprinklerEnabled),
      LogsTab(logs: _liveLogs),
      SettingsTab(
        isAutoSprinklerEnabled: _isAutoSprinklerEnabled,
        onToggleAutoSprinkler: _toggleAutoSprinkler,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Garden Guardian'),
        backgroundColor: Colors.green.shade700,
        foregroundColor: Colors.white,
        centerTitle: true,
      ),
      body: pages[_currentPageIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentPageIndex,
        onDestinationSelected: (int index) {
          setState(() {
            _currentPageIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            selectedIcon: Icon(Icons.home),
            icon: Icon(Icons.home_outlined),
            label: 'Home',
          ),
          NavigationDestination(
            selectedIcon: Icon(Icons.device_hub),
            icon: Icon(Icons.device_hub_outlined),
            label: 'Hub',
          ),
          NavigationDestination(
            selectedIcon: Icon(Icons.history),
            icon: Icon(Icons.history_outlined),
            label: 'Logs',
          ),
          NavigationDestination(
            selectedIcon: Icon(Icons.settings),
            icon: Icon(Icons.settings_outlined),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

// --- HOME TAB ---
class HomeTab extends StatelessWidget {
  final int catCount;

  const HomeTab({super.key, required this.catCount});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'System Status',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Card(
            color: Colors.green.shade50,
            child: const ListTile(
              leading: Icon(Icons.check_circle, color: Colors.green, size: 40),
              title: Text('Guardian is Active'),
              subtitle: Text('AI Model is loaded and systems are monitoring.'),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        const Icon(Icons.pest_control_rodent, size: 32, color: Colors.orange),
                        const SizedBox(height: 8),
                        const Text('Cats Detected', style: TextStyle(fontWeight: FontWeight.bold)),
                        Text('$catCount Today', style: const TextStyle(fontSize: 18, color: Colors.black87)),
                      ],
                    ),
                  ),
                ),
              ),
              const Expanded(
                child: Card(
                  child: Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        Icon(Icons.water_drop, size: 32, color: Colors.blue),
                        SizedBox(height: 8),
                        Text('Sprinkler Used', style: TextStyle(fontWeight: FontWeight.bold)),
                        Text('Ready', style: TextStyle(fontSize: 18)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          )
        ],
      ),
    );
  }
}

// --- HUB TAB (UPDATED WITH SENTRY INDICATOR) ---
class HubTab extends StatelessWidget {
  final bool isAutoSprinklerEnabled;

  const HubTab({
    super.key,
    required this.isAutoSprinklerEnabled,
  });

  final String streamUrl = 'http://172.20.10.5:81/stream';

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Live Camera Feed',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Container(
              height: 260,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 4))],
              ),
              clipBehavior: Clip.hardEdge,
              child: Mjpeg(
                isLive: true,
                stream: streamUrl,
                error: (context, error, stack) {
                  return const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.wifi_off, color: Colors.white54, size: 60),
                      SizedBox(height: 12),
                      Text('Stream Disconnected', style: TextStyle(color: Colors.white54)),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 32),
            const Text(
              'Hardware Status',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),

            // --- SENTRY MODE INDICATOR ---
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                decoration: BoxDecoration(
                  color: isAutoSprinklerEnabled ? Colors.green.shade100 : Colors.red.shade100,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isAutoSprinklerEnabled ? Colors.green.shade400 : Colors.red.shade400,
                    width: 2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isAutoSprinklerEnabled ? Icons.radar : Icons.power_off,
                      color: isAutoSprinklerEnabled ? Colors.green.shade800 : Colors.red.shade800,
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      isAutoSprinklerEnabled ? 'SENTRY ARMED' : 'SYSTEM OFFLINE',
                      style: TextStyle(
                        color: isAutoSprinklerEnabled ? Colors.green.shade800 : Colors.red.shade800,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // -----------------------------
          ],
        ),
      ),
    );
  }
}

// --- LOGS TAB ---
class LogsTab extends StatelessWidget {
  final List<Map<String, dynamic>> logs;

  const LogsTab({super.key, required this.logs});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Activity Logs',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: logs.isEmpty
                ? const Center(child: Text("No activity yet. Monitoring..."))
                : ListView.builder(
              itemCount: logs.length,
              itemBuilder: (context, index) {
                final log = logs[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: (log["color"] as Color).withValues(alpha: 0.2),
                      child: Icon(log["icon"], color: log["color"]),
                    ),
                    title: Text(
                      log["title"],
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                    subtitle: Text(log["time"]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// --- SETTINGS TAB ---
class SettingsTab extends StatefulWidget {
  final bool isAutoSprinklerEnabled;
  final ValueChanged<bool> onToggleAutoSprinkler;

  const SettingsTab({
    super.key,
    required this.isAutoSprinklerEnabled,
    required this.onToggleAutoSprinkler,
  });

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  bool _notificationsEnabled = true;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        const Text(
          'Device Configuration',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        ListTile(
          leading: const Icon(Icons.wifi),
          title: const Text('ESP32-CAM IP Address'),
          subtitle: const Text('172.20.10.5'),
          trailing: IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () {
              debugPrint("Edit IP tapped");
            },
          ),
        ),
        const Divider(),
        const SizedBox(height: 16),
        const Text(
          'Automation & Alerts',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          title: const Text('Automatic Sprinkler'),
          subtitle: const Text('Spray water when a cat is detected'),
          secondary: const Icon(Icons.autorenew),
          value: widget.isAutoSprinklerEnabled,
          onChanged: widget.onToggleAutoSprinkler,
        ),
        SwitchListTile(
          title: const Text('Push Notifications'),
          subtitle: const Text('Get alerted when motion is detected'),
          secondary: const Icon(Icons.notifications),
          value: _notificationsEnabled,
          onChanged: (bool value) {
            setState(() {
              _notificationsEnabled = value;
            });
          },
        ),
      ],
    );
  }
}