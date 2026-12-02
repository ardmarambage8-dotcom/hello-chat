import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_options.dart';
import 'auth_screens.dart';
import 'tabs.dart';

const String kDbUrl =
    'https://hello-chat-app-36ce0-default-rtdb.asia-southeast1.firebasedatabase.app';

const Color kPrimaryBlue = Color(0xFF2196F3);
const Color kLightBlueBubble = Color(0xFFD6ECFF);
const Color kLightBrownBg = Color(0xFFEFE4D8);

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

Future<void> initNotifications() async {
  try {
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const InitializationSettings initSettings =
        InitializationSettings(android: androidSettings);
    await flutterLocalNotificationsPlugin.initialize(initSettings);

    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'hello_chat_channel',
      'Hello Messages',
      description: 'Notifications for new messages in Hello',
      importance: Importance.max,
      playSound: true,
    );
    await flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  } catch (e) {
    debugPrint('Notification init skipped: $e');
  }
}

Future<void> requestNotifPermissionSafe() async {
  try {
    final androidPlugin =
        flutterLocalNotificationsPlugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();
  } catch (e) {
    debugPrint('Notification permission skipped: $e');
  }
}

Future<void> showMessageNotification(String senderName, String body) async {
  try {
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      'hello_chat_channel',
      'Hello Messages',
      channelDescription: 'Notifications for new messages in Hello',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );
    const NotificationDetails details =
        NotificationDetails(android: androidDetails);
    await flutterLocalNotificationsPlugin.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      senderName,
      body,
      details,
    );
  } catch (e) {
    debugPrint('Show notification error: $e');
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? initError;
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.android);
  } catch (e) {
    initError = e.toString();
  }
  await initNotifications();
  runApp(HelloApp(initError: initError));
}

class HelloApp extends StatelessWidget {
  final String? initError;
  const HelloApp({super.key, this.initError});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Hello',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: kPrimaryBlue,
          primary: kPrimaryBlue,
        ),
        useMaterial3: true,
      ),
      home: initError != null
          ? Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Firebase Error:\n$initError',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.red, fontSize: 16),
                  ),
                ),
              ),
            )
          : const AuthGate(),
    );
  }
}

class MainNavigationScreen extends StatefulWidget {
  final String myPhone;
  final String myName;
  const MainNavigationScreen({
    super.key,
    required this.myPhone,
    required this.myName,
  });

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with WidgetsBindingObserver {
  int _currentIndex = 0;
  late String _currentName;
  StreamSubscription? _notifySub;

  DatabaseReference get _db =>
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: kDbUrl)
          .ref();

  @override
  void initState() {
    super.initState();
    _currentName = widget.myName;
    WidgetsBinding.instance.addObserver(this);
    requestNotifPermissionSafe();
    _setOnline(true);
    _listenForIncomingNotifications();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notifySub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _setOnline(true);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _setOnline(false);
    }
  }

  Future<void> _setOnline(bool status) async {
    try {
      await _db.child('users').child(widget.myPhone).update({
        'online': status,
        'lastSeen': ServerValue.timestamp,
      });
    } catch (_) {}
  }

  void _listenForIncomingNotifications() {
    _notifySub = _db
        .child('notifications')
        .child(widget.myPhone)
        .onChildAdded
        .listen((e) async {
      if (e.snapshot.value == null) return;
      final prefs = await SharedPreferences.getInstance();
      final enabled = prefs.getBool('notif_enabled') ?? true;
      final data = Map.from(e.snapshot.value as Map);
      if (enabled) {
        await showMessageNotification(
          data['senderName'] ?? 'Hello',
          data['preview'] ?? 'New message',
        );
      }
      e.snapshot.ref.remove();
    });
  }

  Future<void> _logout() async {
    await _setOnline(false);
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['Hello', 'Friends', 'Settings'];

    final pages = [
      ChatsTab(myPhone: widget.myPhone, myName: _currentName),
      FriendsTab(myPhone: widget.myPhone, myName: _currentName),
      SettingsTab(
        myPhone: widget.myPhone,
        myName: _currentName,
        onNameChanged: (newName) => setState(() => _currentName = newName),
        onLogout: _logout,
      ),
    ];

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        backgroundColor: kPrimaryBlue,
        foregroundColor: Colors.white,
        elevation: 1,
        title: Text(
          titles[_currentIndex],
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.only(bottom: 84),
        child: IndexedStack(index: _currentIndex, children: pages),
      ),
      bottomNavigationBar: GlassSlidingNavBar(
        currentIndex: _currentIndex,
        onTap: (idx) => setState(() => _currentIndex = idx),
      ),
    );
  }
}

class GlassSlidingNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const GlassSlidingNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final alignments = [
      Alignment.centerLeft,
      Alignment.center,
      Alignment.centerRight,
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            height: 64,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.68),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(
                color: Colors.white.withOpacity(0.85),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.blue.withOpacity(0.14),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final itemWidth = constraints.maxWidth / 3;
                return Stack(
                  children: [
                    AnimatedAlign(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      alignment: alignments[currentIndex],
                      child: Container(
                        width: itemWidth,
                        height: double.infinity,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              kPrimaryBlue.withOpacity(0.28),
                              Colors.lightBlueAccent.withOpacity(0.16),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.9),
                            width: 1.2,
                          ),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        _navItem(0, Icons.chat_bubble_rounded, 'Chats'),
                        _navItem(1, Icons.people_alt_rounded, 'Friends'),
                        _navItem(2, Icons.settings_rounded, 'Settings'),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _navItem(int idx, IconData icon, String label) {
    final selected = currentIndex == idx;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onTap(idx),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 22,
              color: selected ? kPrimaryBlue : Colors.blueGrey[600],
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                color: selected ? kPrimaryBlue : Colors.blueGrey[700],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
