import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'firebase_options.dart';
import 'auth_screens.dart';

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
