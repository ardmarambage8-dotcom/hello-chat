import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'firebase_options.dart';

const String kDbUrl =
    'https://hello-chat-app-36ce0-default-rtdb.asia-southeast1.firebasedatabase.app';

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
          seedColor: const Color(0xFF008069),
          primary: const Color(0xFF008069),
        ),
        useMaterial3: true,
      ),
      home: initError != null
          ? Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Firebase දෝෂයකි:\n$initError',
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

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  String? _myPhone;
  String? _myName;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _checkLogin();
  }

  Future<void> _checkLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final savedPhone = prefs.getString('user_phone');
    final savedName = prefs.getString('user_name');
    setState(() {
      if (savedPhone != null &&
          savedPhone.isNotEmpty &&
          savedName != null &&
          savedName.isNotEmpty) {
        _myPhone = savedPhone;
        _myName = savedName;
      }
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_myPhone != null && _myName != null) {
      return MainNavigationScreen(myPhone: _myPhone!, myName: _myName!);
    }
    return const LoginScreen();
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  bool _isRegister = true;
  bool _busy = false;

  DatabaseReference get _db =>
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: kDbUrl)
          .ref();

  String _cleanPhone(String raw) => raw.replaceAll(RegExp(r'[^0-9]'), '');

  Future<void> _submit() async {
    final phone = _cleanPhone(_phoneCtrl.text.trim());
    final pin = _pinCtrl.text.trim();
    final name = _nameCtrl.text.trim();

    if (phone.length < 9) {
      _showMsg('නිවැරදි Phone Number එකක් ඇතුළත් කරන්න.');
      return;
    }
    if (pin.length < 4) {
      _showMsg('අංක 4ක රහස් PIN එකක් ඇතුළත් කරන්න.');
      return;
    }
    if (_isRegister && name.isEmpty) {
      _showMsg('ඔබේ නම ඇතුළත් කරන්න.');
      return;
    }

    setState(() => _busy = true);
    try {
      final userRef = _db.child('users').child(phone);
      final snap = await userRef.get();

      if (_isRegister) {
        if (snap.exists) {
          _showMsg('මෙම අංකය දැනටමත් ලියාපදිංචි වී ඇත. Login වෙන්න.');
          setState(() => _busy = false);
          return;
        }
        await userRef.set({
          'name': name,
          'phone': phone,
          'pin': pin,
          'online': true,
          'lastSeen': ServerValue.timestamp,
        });
        await _saveAndEnter(phone, name);
      } else {
        if (!snap.exists) {
          _showMsg('මෙම අංකය සොයාගත නොහැක. මුලින් Register වෙන්න.');
          setState(() => _busy = false);
          return;
        }
        final data = Map<String, dynamic>.from(snap.value as Map);
        if (data['pin'] != pin) {
          _showMsg('PIN අංකය වැරදියි!');
          setState(() => _busy = false);
          return;
        }
        await userRef.update({'online': true});
        await _saveAndEnter(phone, data['name'] ?? phone);
      }
    } catch (e) {
      _showMsg('දෝෂයකි: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _saveAndEnter(String phone, String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_phone', phone);
    await prefs.setString('user_name', name);
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => MainNavigationScreen(myPhone: phone, myName: name),
      ),
    );
  }

  void _showMsg(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFECE5DD),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Card(
            elevation: 4,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircleAvatar(
                    radius: 36,
                    backgroundColor: Color(0xFF008069),
                    child: Icon(Icons.chat_bubble_rounded,
                        size: 38, color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Hello',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF008069),
                    ),
                  ),
                  Text(
                    _isRegister ? 'නව ගිණුමක් සාදන්න' : 'ඔබේ ගිණුමට ඇතුළු වන්න',
                    style: TextStyle(color: Colors.grey[700]),
                  ),
                  const SizedBox(height: 20),
                  if (_isRegister) ...[
                    TextField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'ඔබේ නම (Name)',
                        prefixIcon: Icon(Icons.person),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  TextField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'දුරකථන අංකය (07XXXXXXXX)',
                      prefixIcon: Icon(Icons.phone),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _pinCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'අංක 4ක රහස් PIN එක',
                      prefixIcon: Icon(Icons.lock),
                      border: OutlineInputBorder(),
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF008069),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const CircularProgressIndicator(color: Colors.white)
                          : Text(
                              _isRegister ? 'Register වෙන්න' : 'Login වෙන්න',
                              style: const TextStyle(fontSize: 16),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => setState(() => _isRegister = !_isRegister),
                    child: Text(
                      _isRegister
                          ? 'දැනටමත් ගිණුමක් තිබේද? Login වෙන්න'
                          : 'අලුත් කෙනෙක්ද? Register වෙන්න',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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
  StreamSubscription? _notifySub;
  final int _appStartTime = DateTime.now().millisecondsSinceEpoch;

  DatabaseReference get _db =>
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: kDbUrl)
          .ref();

  @override
  void initState() {
    super.initState();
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
    _notifySub =
        _db.child('notifications').child(widget.myPhone).onChildAdded.listen((e) {
      if (e.snapshot.value == null) return;
      final data = Map<String, dynamic>.from(e.snapshot.value as Map);
      final ts = (data['timestamp'] ?? 0) as int;
      if (ts >= _appStartTime) {
        showMessageNotification(
          data['senderName'] ?? 'Hello',
          data['preview'] ?? 'නව පණිවිඩයක්',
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
    final titles = ['Hello', 'යාළුවෝ සොයන්න', 'Settings'];

    final pages = [
      ChatsTab(myPhone: widget.myPhone, myName: widget.myName),
      FriendsTab(myPhone: widget.myPhone, myName: widget.myName),
      SettingsTab(
        myPhone: widget.myPhone,
        myName: widget.myName,
        onLogout: _logout,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF008069),
        foregroundColor: Colors.white,
        title: Text(
          titles[_currentIndex],
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (idx) => setState(() => _currentIndex = idx),
        indicatorColor: const Color(0xFF008069).withOpacity(0.18),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble, color: Color(0xFF008069)),
            label: 'Chats',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people, color: Color(0xFF008069)),
            label: 'යාළුවෝ',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings, color: Color(0xFF008069)),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

// ==========================================
// 1. CHATS TAB (සක්‍රිය කතාබහ ලැයිස්තුව)
// ==========================================
class ChatsTab extends StatelessWidget {
  final String myPhone;
  final String myName;

  const ChatsTab({super.key, required this.myPhone, required this.myName});

  DatabaseReference get _db =>
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: kDbUrl)
          .ref();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DatabaseEvent>(
      stream: _db.child('recent_chats').child(myPhone).onValue,
      builder: (context, snapshot) {
        final List> chatList = [];

        if (snapshot.hasData && snapshot.data!.snapshot.value != null) {
          final raw =
              Map<String, dynamic>.from(snapshot.data!.snapshot.value as Map);
          for (final entry in raw.values) {
            chatList.add(Map<String, dynamic>.from(entry as Map));
          }
          chatList.sort((a, b) =>
              (b['timestamp'] ?? 0).compareTo(a['timestamp'] ?? 0));
        }

        return ListView(
          children: [
            // Saved Messages (Self Chat for Notes & Testing)
            ListTile(
              leading: const CircleAvatar(
                radius: 24,
                backgroundColor: Color(0xFF128C7E),
                child: Icon(Icons.bookmark, color: Colors.white),
              ),
              title: Text(
                '$myName (මටම / Saved)',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text('පෞද්ගලික සටහන් සහ ගොනු තබාගන්න'),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(
                      myPhone: myPhone,
                      myName: myName,
                      peerPhone: myPhone,
                      peerName: '$myName (Saved)',
                    ),
                  ),
                );
              },
            ),
            const Divider(height: 1),
            if (chatList.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 60, left: 24, right: 24),
                child: Column(
                  children: [
                    Icon(Icons.forum_outlined,
                        size: 64, color: Colors.grey[400]),
                    const SizedBox(height: 12),
                    Text(
                      'තවමත් පණිවිඩ කිසිවක් නැත.\nපහළ "යාළුවෝ" බටන් එක ඔබා කෙනෙක් තෝරා කතාබහ අරඹන්න!',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey[600], fontSize: 15),
                    ),
                  ],
                ),
              )
            else
              ...chatList.map((c) {
                final peerPhone = (c['peerPhone'] ?? '').toString();
                final peerName = (c['peerName'] ?? peerPhone).toString();
                final lastMsg = (c['lastMessage'] ?? '').toString();
                final ts = (c['timestamp'] ?? 0) as int;
                final timeStr = ts > 0
                    ? DateFormat('hh:mm a')
                        .format(DateTime.fromMillisecondsSinceEpoch(ts))
                    : '';

                return Column(
                  children: [
                    ListTile(
                      leading: CircleAvatar(
                        radius: 24,
                        backgroundColor: const Color(0xFF008069),
                        child: Text(
                          peerName.isNotEmpty ? peerName[0].toUpperCase() : '?',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                          ),
                        ),
                      ),
                      title: Text(
                        peerName,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        lastMsg,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Text(
                        timeStr,
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ChatScreen(
                              myPhone: myPhone,
                              myName: myName,
                              peerPhone: peerPhone,
                              peerName: peerName,
                            ),
                          ),
                        );
                      },
                    ),
                    const Divider(height: 1),
                  ],
                );
              }),
          ],
        );
      },
    );
  }
}

// ==========================================
// 2. FRIENDS TAB (යාළුවෝ සොයන තිරය)
// ==========================================
class FriendsTab extends StatefulWidget {
  final String myPhone;
  final String myName;

  const FriendsTab({super.key, required this.myPhone, required this.myName});

  @override
  State<FriendsTab> createState() => _FriendsTabState();
}

class _FriendsTabState extends State<FriendsTab> {
  String _search = '';

  DatabaseReference get _db =>
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: kDbUrl)
          .ref();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: TextField(
            onChanged: (v) => setState(() => _search = v.toLowerCase()),
            decoration: InputDecoration(
              hintText: 'යාළුවාගේ නම හෝ Phone අංකය සොයන්න...',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Colors.grey[200],
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(25),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder<DatabaseEvent>(
            stream: _db.child('users').onValue,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final raw = snapshot.data!.snapshot.value;
              if (raw == null) {
                return const Center(child: Text('තවමත් පරිශීලකයන් නොමැත.'));
              }
              final usersMap = Map<String, dynamic>.from(raw as Map);
              final users = usersMap.values
                  .map((e) => Map<String, dynamic>.from(e as Map))
                  .where((u) => u['phone'] != widget.myPhone)
                  .where((u) {
                final n = (u['name'] ?? '').toString().toLowerCase();
                final p = (u['phone'] ?? '').toString();
                return n.contains(_search) || p.contains(_search);
              }).toList();

              if (users.isEmpty) {
                return const Center(
                  child: Text('වෙනත් පරිශීලකයන් හමු නොවීය.'),
                );
              }

              return ListView.separated(
                itemCount: users.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final u = users[index];
                  final peerPhone = u['phone'].toString();
                  final peerName = u['name'].toString();
                  final isOnline = u['online'] == true;

                  return ListTile(
                    leading: Stack(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: const Color(0xFF008069),
                          child: Text(
                            peerName.isNotEmpty
                                ? peerName[0].toUpperCase()
                                : '?',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                        ),
                        if (isOnline)
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 13,
                              height: 13,
                              decoration: BoxDecoration(
                                color: Colors.greenAccent[400],
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: Colors.white, width: 2),
                              ),
                            ),
                          ),
                      ],
                    ),
                    title: Text(
                      peerName,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      isOnline ? 'Online' : peerPhone,
                      style: TextStyle(
                        color: isOnline ? Colors.green[700] : Colors.grey,
                      ),
                    ),
                    trailing: const Icon(Icons.chat, color: Color(0xFF008069)),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChatScreen(
                            myPhone: widget.myPhone,
                            myName: widget.myName,
                            peerPhone: peerPhone,
                            peerName: peerName,
                          ),
                        ),
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

// ==========================================
// 3. SETTINGS TAB (සැකසුම් තිරය)
// ==========================================
class SettingsTab extends StatelessWidget {
  final String myPhone;
  final String myName;
  final VoidCallback onLogout;

  const SettingsTab({
    super.key,
    required this.myPhone,
    required this.myName,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          elevation: 2,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: const Color(0xFF008069),
                  child: Text(
                    myName.isNotEmpty ? myName[0].toUpperCase() : '?',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        myName,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        myPhone,
                        style: TextStyle(fontSize: 15, color: Colors.grey[700]),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        const ListTile(
          leading: Icon(Icons.info_outline, color: Color(0xFF008069)),
          title: Text('Hello Chat App'),
          subtitle: Text('Version 1.1.0'),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout, color: Colors.red),
          title: const Text(
            'ගිණුමෙන් ඉවත් වන්න (Logout)',
            style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
          ),
          subtitle: const Text('වෙනත් ගිණුමකට මාරු වීමට පමණක් භාවිතා කරන්න'),
          onTap: () {
            showDialog(
              context: context,
              builder: (_) => AlertDialog(
                title: const Text('Logout වෙන්නද?'),
                content: const Text(
                    'ඔබ Logout වුවහොත් නැවත Login වීමට Phone අංකය සහ PIN එක ඇතුළත් කිරීමට සිදුවේ.'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('නැත'),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                      onLogout();
                    },
                    child: const Text('Logout',
                        style: TextStyle(color: Colors.red)),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

// ==========================================
// CHAT SCREEN (1-to-1 පෞද්ගලික කතාබහ)
// ==========================================
class ChatScreen extends StatefulWidget {
  final String myPhone;
  final String myName;
  final String peerPhone;
  final String peerName;

  const ChatScreen({
    super.key,
    required this.myPhone,
    required this.myName,
    required this.peerPhone,
    required this.peerName,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  bool _uploading = false;

  DatabaseReference get _db =>
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: kDbUrl)
          .ref();

  String get _chatId {
    final list = [widget.myPhone, widget.peerPhone]..sort();
    return '${list[0]}_${list[1]}';
  }

  Future<void> _sendMessage({
    required String type,
    String? text,
    String? fileBase64,
    String? fileName,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final msgRef = _db.child('chats').child(_chatId).push();

    await msgRef.set({
      'id': msgRef.key,
      'sender': widget.myPhone,
      'senderName': widget.myName,
      'type': type,
      'text': text ?? '',
      'fileBase64': fileBase64 ?? '',
      'fileName': fileName ?? '',
      'timestamp': now,
    });

    final preview = type == 'text'
        ? (text ?? '')
        : (type == 'image' ? '📷 Photo එකක් එවා ඇත' : '📄 PDF: $fileName');

    // Update Recent Chats list for both users (if not self-chat)
    if (widget.myPhone != widget.peerPhone) {
      await _db
          .child('recent_chats')
          .child(widget.myPhone)
          .child(widget.peerPhone)
          .set({
        'peerPhone': widget.peerPhone,
        'peerName': widget.peerName,
        'lastMessage': preview,
        'timestamp': now,
      });

      await _db
          .child('recent_chats')
          .child(widget.peerPhone)
          .child(widget.myPhone)
          .set({
        'peerPhone': widget.myPhone,
        'peerName': widget.myName,
        'lastMessage': preview,
        'timestamp': now,
      });

      await _db.child('notifications').child(widget.peerPhone).push().set({
        'senderName': widget.myName,
        'preview': preview,
        'timestamp': now,
      });
    }
  }

  Future<void> _sendText() async {
    final txt = _msgCtrl.text.trim();
    if (txt.isEmpty) return;
    _msgCtrl.clear();
    await _sendMessage(type: 'text', text: txt);
  }

  Future<void> _pickAndSendPhoto() async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 65,
      maxWidth: 1280,
    );
    if (image == null) return;

    setState(() => _uploading = true);
    try {
      final bytes = await image.readAsBytes();
      if (bytes.length > 2500000) {
        _snack('Photo එක ඉතා විශාලයි (2.5MB ට අඩු එකක් තෝරන්න).');
      } else {
        final b64 = base64Encode(bytes);
        await _sendMessage(
          type: 'image',
          fileBase64: b64,
          fileName: image.name,
        );
      }
    } catch (e) {
      _snack('Photo යැවීමේ දෝෂයකි: $e');
    }
    if (mounted) setState(() => _uploading = false);
  }

  Future<void> _pickAndSendPdf() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (result == null || result.files.single.path == null) return;

    setState(() => _uploading = true);
    try {
      final file = File(result.files.single.path!);
      final bytes = await file.readAsBytes();
      if (bytes.length > 3500000) {
        _snack('PDF ගොනුව 3.5MB ට වඩා කුඩා විය යුතුය.');
      } else {
        final b64 = base64Encode(bytes);
        await _sendMessage(
          type: 'pdf',
          fileBase64: b64,
          fileName: result.files.single.name,
        );
      }
    } catch (e) {
      _snack('PDF යැවීමේ දෝෂයකි: $e');
    }
    if (mounted) setState(() => _uploading = false);
  }

  Future<void> _openPdf(String b64, String fileName) async {
    try {
      final bytes = base64Decode(b64);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes);
      await OpenFilex.open(file.path);
    } catch (e) {
      _snack('PDF විවෘත කළ නොහැක: $e');
    }
  }

  void _openFullImage(Uint8List bytes) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
          ),
          body: Center(
            child: InteractiveViewer(child: Image.memory(bytes)),
          ),
        ),
      ),
    );
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFECE5DD),
      appBar: AppBar(
        backgroundColor: const Color(0xFF008069),
        foregroundColor: Colors.white,
        title: StreamBuilder<DatabaseEvent>(
          stream: _db.child('users').child(widget.peerPhone).onValue,
          builder: (context, snap) {
            bool online = false;
            if (snap.hasData && snap.data!.snapshot.value != null) {
              final d =
                  Map<String, dynamic>.from(snap.data!.snapshot.value as Map);
              online = d['online'] == true;
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.peerName, style: const TextStyle(fontSize: 18)),
                Text(
                  widget.myPhone == widget.peerPhone
                      ? 'Saved Messages'
                      : (online ? 'Online' : widget.peerPhone),
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
              ],
            );
          },
        ),
      ),
      body: Column(
        children: [
          if (_uploading) const LinearProgressIndicator(),
          Expanded(
            child: StreamBuilder<DatabaseEvent>(
              stream: _db
                  .child('chats')
                  .child(_chatId)
                  .orderByChild('timestamp')
                  .onValue,
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final raw = snapshot.data!.snapshot.value;
                if (raw == null) {
                  return const Center(
                    child: Text('පළමු පණිවිඩය යවා කතාබහ අරඹන්න! 👋'),
                  );
                }
                final map = Map<String, dynamic>.from(raw as Map);
                final messages = map.values
                    .map((e) => Map<String, dynamic>.from(e as Map))
                    .toList()
                  ..sort((a, b) =>
                      (a['timestamp'] ?? 0).compareTo(b['timestamp'] ?? 0));

                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (_scrollCtrl.hasClients) {
                    _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
                  }
                });

                return ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.all(10),
                  itemCount: messages.length,
                  itemBuilder: (context, idx) {
                    final m = messages[idx];
                    final isMe = m['sender'] == widget.myPhone;
                    final type = m['type'] ?? 'text';
                    final ts = m['timestamp'] ?? 0;
                    final timeStr = DateFormat('hh:mm a')
                        .format(DateTime.fromMillisecondsSinceEpoch(ts));

                    return Align(
                      alignment:
                          isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: GestureDetector(
                        onLongPress: isMe
                            ? () {
                                showDialog(
                                  context: context,
                                  builder: (_) => AlertDialog(
                                    title: const Text('පණිවිඩය මකන්නද?'),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(context),
                                        child: const Text('නැත'),
                                      ),
                                      TextButton(
                                        onPressed: () {
                                          _db
                                              .child('chats')
                                              .child(_chatId)
                                              .child(m['id'])
                                              .remove();
                                          Navigator.pop(context);
                                        },
                                        child: const Text('මකන්න',
                                            style:
                                                TextStyle(color: Colors.red)),
                                      ),
                                    ],
                                  ),
                                );
                              }
                            : null,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.all(10),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.75,
                          ),
                          decoration: BoxDecoration(
                            color:
                                isMe ? const Color(0xFFDCF8C6) : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black12,
                                blurRadius: 2,
                                offset: Offset(0, 1),
                              )
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (type == 'text')
                                Text(
                                  m['text'] ?? '',
                                  style: const TextStyle(fontSize: 16),
                                ),
                              if (type == 'image') ...[
                                Builder(builder: (_) {
                                  final bytes =
                                      base64Decode(m['fileBase64'] ?? '');
                                  return GestureDetector(
                                    onTap: () => _openFullImage(bytes),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.memory(bytes,
                                          height: 200, fit: BoxFit.cover),
                                    ),
                                  );
                                }),
                              ],
                              if (type == 'pdf') ...[
                                InkWell(
                                  onTap: () => _openPdf(
                                      m['fileBase64'] ?? '',
                                      m['fileName'] ?? 'document.pdf'),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.picture_as_pdf,
                                          color: Colors.red, size: 32),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          m['fileName'] ?? 'PDF Document',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            decoration:
                                                TextDecoration.underline,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 4),
                              Text(
                                timeStr,
                                style: TextStyle(
                                    fontSize: 10, color: Colors.grey[600]),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            color: Colors.white,
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.photo, color: Color(0xFF008069)),
                  tooltip: 'Photo යවන්න',
                  onPressed: _uploading ? null : _pickAndSendPhoto,
                ),
                IconButton(
                  icon: const Icon(Icons.picture_as_pdf, color: Colors.red),
                  tooltip: 'PDF යවන්න',
                  onPressed: _uploading ? null : _pickAndSendPdf,
                ),
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendText(),
                    decoration: InputDecoration(
                      hintText: 'පණිවිඩයක් ලියන්න...',
                      filled: true,
                      fillColor: Colors.grey[100],
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                CircleAvatar(
                  backgroundColor: const Color(0xFF008069),
                  child: IconButton(
                    icon: const Icon(Icons.send, color: Colors.white),
                    onPressed: _sendText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
