import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_options.dart';
import 'auth_screens.dart';
import 'tabs.dart';
import 'glass_widgets.dart';
import 'call_screen.dart';

const String kDbUrl =
    'https://hello-chat-app-36ce0-default-rtdb.asia-southeast1.firebasedatabase.app';

const Color kPrimaryBlue = Color(0xFF2196F3);
const Color kLightBlueBubble = Color(0xFFD6ECFF);
const Color kDarkBlueBubble = Color(0xFF1565C0);
const Color kLightBrownBg = Color(0xFFEFE4D8);
const Color kDarkBrownBg = Color(0xFF231D18);

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

Future<void> initNotifications() async {
  try {
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const InitializationSettings initSettings =
        InitializationSettings(android: androidSettings);
    await flutterLocalNotificationsPlugin.initialize(initSettings);

    const AndroidNotificationChannel msgChannel = AndroidNotificationChannel(
      'hello_chat_channel',
      'Hello Messages',
      description: 'Notifications for new messages in Hello',
      importance: Importance.max,
      playSound: true,
    );
    const AndroidNotificationChannel callChannel = AndroidNotificationChannel(
      'hello_call_channel',
      'Hello Incoming Calls',
      description: 'High-priority alerts for incoming audio and video calls',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
    );
    const AndroidNotificationChannel bgChannel = AndroidNotificationChannel(
      'hello_bg_service',
      'Hello Background Sync',
      description: 'Keeps Hello connected for incoming messages and calls',
      importance: Importance.low,
    );
    final androidImpl = flutterLocalNotificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.createNotificationChannel(msgChannel);
    await androidImpl?.createNotificationChannel(callChannel);
    await androidImpl?.createNotificationChannel(bgChannel);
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

Future<void> showMessageNotification(
  String senderName,
  String body, {
  bool isCall = false,
}) async {
  try {
    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      isCall ? 'hello_call_channel' : 'hello_chat_channel',
      isCall ? 'Hello Incoming Calls' : 'Hello Messages',
      channelDescription: isCall
          ? 'High-priority alerts for incoming audio and video calls'
          : 'Notifications for new messages in Hello',
      importance: Importance.max,
      priority: Priority.max,
      category: isCall
          ? AndroidNotificationCategory.call
          : AndroidNotificationCategory.message,
      fullScreenIntent: isCall,
      playSound: true,
      enableVibration: true,
    );
    final NotificationDetails details =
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

@pragma('vm:entry-point')
void onBgStart(ServiceInstance service) async {
  DartPluginRegistrant.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.android);
  } catch (_) {}
  await initNotifications();

  final prefs = await SharedPreferences.getInstance();
  final myPhone = prefs.getString('user_phone');
  if (myPhone == null || myPhone.isEmpty) return;

  final db =
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: kDbUrl)
          .ref();

  db.child('notifications').child(myPhone).onChildAdded.listen((e) async {
    if (e.snapshot.value == null) return;
    final p = await SharedPreferences.getInstance();
    await p.reload();
    final enabled = p.getBool('notif_enabled') ?? true;
    final data = Map.from(e.snapshot.value as Map);
    final senderPhone = (data['senderPhone'] ?? '').toString();

    bool isLocked = false;
    if (senderPhone.isNotEmpty) {
      final lockSnap =
          await db.child('locked_items').child(myPhone).child(senderPhone).get();
      isLocked = lockSnap.exists;
    }

    if (enabled && !isLocked) {
      await showMessageNotification(
        data['senderName'] ?? 'Hello',
        data['preview'] ?? 'New message',
        isCall: data['isCall'] == true,
      );
    }
    await e.snapshot.ref.remove();
  });
}

Future<void> initBackgroundService() async {
  try {
    final service = FlutterBackgroundService();
    await service.configure(
      androidConfiguration: AndroidConfiguration(
        onStart: onBgStart,
        autoStart: true,
        isForegroundMode: true,
        notificationChannelId: 'hello_bg_service',
        initialNotificationTitle: 'Hello',
        initialNotificationContent: 'Connected for messages & calls',
        foregroundServiceNotificationId: 888,
      ),
      iosConfiguration: IosConfiguration(autoStart: false),
    );
  } catch (e) {
    debugPrint('Background service skipped: $e');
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
  await initBackgroundService();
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
      themeMode: ThemeMode.system,
      theme: ThemeData(
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kPrimaryBlue,
          primary: kPrimaryBlue,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF12151A),
        colorScheme: ColorScheme.fromSeed(
          seedColor: kPrimaryBlue,
          primary: const Color(0xFF42A5F5),
          brightness: Brightness.dark,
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
  StreamSubscription? _callSub;
  Map<String, dynamic>? _incomingCall;

  DatabaseReference get _db =>
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: kDbUrl)
          .ref();

  @override
  void initState() {
    super.initState();
    _currentName = widget.myName;
    WidgetsBinding.instance.addObserver(this);
    requestNotifPermissionSafe();
    FlutterBackgroundService().startService();
    _setOnline(true);
    _listenForIncomingNotifications();
    _listenForIncomingCalls();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notifySub?.cancel();
    _callSub?.cancel();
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
      final senderPhone = (data['senderPhone'] ?? '').toString();

      bool isLocked = false;
      if (senderPhone.isNotEmpty) {
        final lockSnap = await _db
            .child('locked_items')
            .child(widget.myPhone)
            .child(senderPhone)
            .get();
        isLocked = lockSnap.exists;
      }

      if (enabled && !isLocked) {
        await showMessageNotification(
          data['senderName'] ?? 'Hello',
          data['preview'] ?? 'New message',
          isCall: data['isCall'] == true,
        );
      }
      e.snapshot.ref.remove();
    });
  }

  void _listenForIncomingCalls() {
    _callSub = _db
        .child('incoming_calls')
        .child(widget.myPhone)
        .onValue
        .listen((event) async {
      if (!mounted) return;
      if (event.snapshot.value == null) {
        setState(() => _incomingCall = null);
      } else {
        final map = Map<String, dynamic>.from(event.snapshot.value as Map);
        final callerPhone = (map['callerPhone'] ?? '').toString();
        if (callerPhone.isNotEmpty) {
          final lockSnap = await _db
              .child('locked_items')
              .child(widget.myPhone)
              .child(callerPhone)
              .get();
          if (lockSnap.exists) {
            // Silently hide call pill for locked contacts
            if (mounted) setState(() => _incomingCall = null);
            return;
          }
        }
        if (mounted) setState(() => _incomingCall = map);
      }
    });
  }

  Future<void> _answerIncomingCall() async {
    final call = _incomingCall;
    if (call == null) return;
    setState(() => _incomingCall = null);
    final callerPhone = call['callerPhone'].toString();
    final callerName = call['callerName'].toString();
    final isVideo = call['isVideo'] == true;

    await _db
        .child('recent_chats')
        .child(widget.myPhone)
        .child(callerPhone)
        .update({'missedCall': false});

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CallScreen(
          myPhone: widget.myPhone,
          myName: _currentName,
          peerPhone: callerPhone,
          peerName: callerName,
          callId: call['callId'].toString(),
          isCaller: false,
          isVideo: isVideo,
        ),
      ),
    );
  }

  Future<void> _rejectIncomingCall() async {
    final call = _incomingCall;
    setState(() => _incomingCall = null);
    if (call == null) return;
    try {
      final callerPhone = call['callerPhone'].toString();
      final callerName = call['callerName'].toString();
      final isVideo = call['isVideo'] == true;
      await _db
          .child('calls')
          .child(call['callId'].toString())
          .update({'status': 'rejected'});
      await _db
          .child('recent_chats')
          .child(widget.myPhone)
          .child(callerPhone)
          .set({
        'peerPhone': callerPhone,
        'peerName': callerName,
        'missedCall': true,
        'missedVideo': isVideo,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
      await _db.child('incoming_calls').child(widget.myPhone).remove();
    } catch (_) {}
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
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

    return Stack(
      children: [
        Scaffold(
          extendBody: true,
          appBar: AppBar(
            backgroundColor: isDark ? const Color(0xFF1565C0) : kPrimaryBlue,
            foregroundColor: Colors.white,
            elevation: 1,
            title: Text(
              titles[_currentIndex],
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          body: Padding(
            padding: const EdgeInsets.only(bottom: 86),
            child: IndexedStack(index: _currentIndex, children: pages),
          ),
          bottomNavigationBar: DarkGlassLensNavBar(
            currentIndex: _currentIndex,
            onTap: (idx) => setState(() => _currentIndex = idx),
          ),
        ),
        if (_incomingCall != null)
          EdgeIncomingCallPill(
            callerName: (_incomingCall!['callerName'] ?? 'Incoming').toString(),
            isVideo: _incomingCall!['isVideo'] == true,
            onAnswer: _answerIncomingCall,
            onReject: _rejectIncomingCall,
          ),
      ],
    );
  }
}

class DarkGlassLensNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const DarkGlassLensNavBar({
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
        borderRadius: BorderRadius.circular(34),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            height: 68,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFF141820).withOpacity(0.86),
              borderRadius: BorderRadius.circular(34),
              border: Border.all(
                color: Colors.white.withOpacity(0.18),
                width: 1.4,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.38),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final itemWidth = constraints.maxWidth / 3;
                return Stack(
                  children: [
                    Row(
                      children: [
                        _navItem(0, Icons.chat_bubble_rounded, 'Chats'),
                        _navItem(1, Icons.people_alt_rounded, 'Friends'),
                        _navItem(2, Icons.settings_rounded, 'Settings'),
                      ],
                    ),
                    IgnorePointer(
                      child: AnimatedAlign(
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                        alignment: alignments[currentIndex],
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(28),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 2.2, sigmaY: 2.2),
                            child: Container(
                              width: itemWidth,
                              height: double.infinity,
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.white.withOpacity(0.26),
                                    Colors.lightBlueAccent.withOpacity(0.14),
                                    Colors.white.withOpacity(0.06),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.55),
                                  width: 1.3,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.lightBlueAccent
                                        .withOpacity(0.22),
                                    blurRadius: 12,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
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
              size: 23,
              color: selected ? Colors.lightBlueAccent : Colors.grey[400],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                color: selected ? Colors.white : Colors.grey[400],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
