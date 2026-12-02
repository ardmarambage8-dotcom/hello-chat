import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'main.dart';
import 'auth_screens.dart';
import 'chat_screen.dart';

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
  final int _appStartTime = DateTime.now().millisecondsSinceEpoch;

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
      final ts = (data['timestamp'] ?? 0) as int;
      if (enabled && ts >= _appStartTime) {
        showMessageNotification(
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

class ChatsTab extends StatelessWidget {
  final String myPhone;
  final String myName;

  const ChatsTab({super.key, required this.myPhone, required this.myName});

  DatabaseReference get _db =>
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: kDbUrl)
          .ref();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _db.child('recent_chats').child(myPhone).onValue,
      builder: (context, AsyncSnapshot<DatabaseEvent> snapshot) {
        final chatItems = [];
        if (snapshot.hasData && snapshot.data!.snapshot.value != null) {
          final raw = Map.from(snapshot.data!.snapshot.value as Map);
          for (final entry in raw.values) {
            chatItems.add(Map.from(entry as Map));
          }
          chatItems.sort((a, b) =>
              (b['timestamp'] ?? 0).compareTo(a['timestamp'] ?? 0));
        }

        return ListView.separated(
          itemCount: chatItems.length + 1,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            if (index == 0) {
              return ListTile(
                leading: const CircleAvatar(
                  radius: 24,
                  backgroundColor: kPrimaryBlue,
                  child: Icon(Icons.bookmark, color: Colors.white),
                ),
                title: Text(
                  '$myName (Saved Messages)',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text('Personal notes, photos & files'),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ChatScreen(
                        myPhone: myPhone,
                        myName: myName,
                        peerPhone: myPhone,
                        peerName: 'Saved Messages',
                      ),
                    ),
                  );
                },
              );
            }

            final c = chatItems[index - 1];
            final peerPhone = (c['peerPhone'] ?? '').toString();
            final peerName = (c['peerName'] ?? peerPhone).toString();
            final lastMsg = (c['lastMessage'] ?? '').toString();
            final ts = (c['timestamp'] ?? 0) as int;
            final timeStr = ts > 0
                ? DateFormat('hh:mm a')
                    .format(DateTime.fromMillisecondsSinceEpoch(ts))
                : '';

            return ListTile(
              leading: CircleAvatar(
                radius: 24,
                backgroundColor: kPrimaryBlue,
                child: Text(
                  peerName.isNotEmpty ? peerName[0].toUpperCase() : '?',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
              ),
              title: Text(peerName,
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(lastMsg,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: Text(timeStr,
                  style: TextStyle(fontSize: 12, color: Colors.grey[600])),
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
            );
          },
        );
      },
    );
  }
}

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
              hintText: 'Search by name or phone number...',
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
          child: StreamBuilder(
            stream: _db.child('users').onValue,
            builder: (context, AsyncSnapshot<DatabaseEvent> snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final raw = snapshot.data!.snapshot.value;
              if (raw == null) {
                return const Center(child: Text('No users found yet.'));
              }
              final usersMap = Map.from(raw as Map);
              final users = usersMap.values
                  .map((e) => Map.from(e as Map))
                  .where((u) => u['phone'] != widget.myPhone)
                  .where((u) {
                final n = (u['name'] ?? '').toString().toLowerCase();
                final p = u['hideNumber'] == true
                    ? ''
                    : (u['phone'] ?? '').toString();
                return n.contains(_search) || p.contains(_search);
              }).toList();

              if (users.isEmpty) {
                return const Center(child: Text('No friends found.'));
              }

              return ListView.separated(
                itemCount: users.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final u = users[index];
                  final peerPhone = u['phone'].toString();
                  final peerName = u['name'].toString();
                  final isOnline = u['online'] == true;
                  final hideNum = u['hideNumber'] == true;
                  final photoB64 = (u['photoBase64'] ?? '').toString();

                  return ListTile(
                    leading: Stack(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: kPrimaryBlue,
                          backgroundImage: photoB64.isNotEmpty
                              ? MemoryImage(base64Decode(photoB64))
                              : null,
                          child: photoB64.isEmpty
                              ? Text(
                                  peerName.isNotEmpty
                                      ? peerName[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 18,
                                  ),
                                )
                              : null,
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              color: isOnline ? Colors.green : Colors.red,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                          ),
                        ),
                      ],
                    ),
                    title: Text(peerName,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: BoxDecoration(
                            color: isOnline ? Colors.green : Colors.red,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Text(
                          isOnline
                              ? 'Online'
                              : (hideNum ? 'Hidden Number' : peerPhone),
                          style: TextStyle(
                              color: isOnline ? Colors.green[700] : Colors.grey),
                        ),
                      ],
                    ),
                    trailing: const Icon(Icons.chat, color: kPrimaryBlue),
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

class SettingsTab extends StatelessWidget {
  final String myPhone;
  final String myName;
  final ValueChanged<String> onNameChanged;
  final VoidCallback onLogout;

  const SettingsTab({
    super.key,
    required this.myPhone,
    required this.myName,
    required this.onNameChanged,
    required this.onLogout,
  });

  DatabaseReference get _db =>
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: kDbUrl)
          .ref();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _db.child('users').child(myPhone).onValue,
      builder: (context, AsyncSnapshot<DatabaseEvent> snap) {
        String photoB64 = '';
        String displayName = myName;
        if (snap.hasData && snap.data!.snapshot.value != null) {
          final d = Map.from(snap.data!.snapshot.value as Map);
          photoB64 = (d['photoBase64'] ?? '').toString();
          displayName = (d['name'] ?? myName).toString();
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: kPrimaryBlue,
                      backgroundImage: photoB64.isNotEmpty
                          ? MemoryImage(base64Decode(photoB64))
                          : null,
                      child: photoB64.isEmpty
                          ? Text(
                              displayName.isNotEmpty
                                  ? displayName[0].toUpperCase()
                                  : '?',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(displayName,
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text(myPhone,
                              style: TextStyle(
                                  fontSize: 15, color: Colors.grey[700])),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.account_circle, color: kPrimaryBlue),
              title: const Text('Account Settings',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Profile Photo, Nickname'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final updated = await Navigator.push<String>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AccountSettingsScreen(
                      myPhone: myPhone,
                      initialName: displayName,
                    ),
                  ),
                );
                if (updated != null && updated.isNotEmpty) {
                  onNameChanged(updated);
                }
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.chat, color: kPrimaryBlue),
              title: const Text('Chat Settings',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Block Number, Hide Number, Notification'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatSettingsScreen(myPhone: myPhone),
                  ),
                );
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout, color: Colors.red),
              title: const Text(
                'Logout',
                style:
                    TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
              ),
              subtitle: const Text('Sign out from this account'),
              onTap: () {
                showDialog(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('Logout?'),
                    content: const Text(
                        'You will need your phone number and PIN to log back in.'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel'),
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
      },
    );
  }
}
