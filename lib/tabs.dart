import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:intl/intl.dart';
import 'main.dart';
import 'auth_screens.dart';
import 'chat_screen.dart';
import 'glass_widgets.dart';
import 'call_screen.dart';

class ChatsTab extends StatelessWidget {
  final String myPhone;
  final String myName;

  const ChatsTab({super.key, required this.myPhone, required this.myName});

  DatabaseReference get _db =>
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: kDbUrl)
          .ref();

  Future<void> _acceptRequest(BuildContext context, Map req) async {
    final peerPhone = req['senderPhone'].toString();
    final peerName = req['senderName'].toString();
    final ts = req['timestamp'] ?? DateTime.now().millisecondsSinceEpoch;

    await _db.child('recent_chats').child(myPhone).child(peerPhone).set({
      'peerPhone': peerPhone,
      'peerName': peerName,
      'timestamp': ts,
    });

    await _db.child('recent_chats').child(peerPhone).child(myPhone).set({
      'peerPhone': myPhone,
      'peerName': myName,
      'timestamp': ts,
    });

    await _db.child('chat_requests').child(myPhone).child(peerPhone).remove();

    if (context.mounted) {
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
    }
  }

  Future<void> _declineRequest(String peerPhone) async {
    final list = [myPhone, peerPhone]..sort();
    final chatId = '${list[0]}_${list[1]}';
    await _db.child('chat_requests').child(myPhone).child(peerPhone).remove();
    await _db.child('chats').child(chatId).remove();
  }

  Future<void> _directCallFromMenu(
    BuildContext context, {
    required String peerPhone,
    required String peerName,
    required bool isVideo,
  }) async {
    Navigator.pop(context);
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db
        .child('recent_chats')
        .child(myPhone)
        .child(peerPhone)
        .update({'missedCall': false, 'timestamp': now});
    await _db.child('recent_chats').child(peerPhone).child(myPhone).set({
      'peerPhone': myPhone,
      'peerName': myName,
      'missedCall': true,
      'missedVideo': isVideo,
      'timestamp': now,
    });

    await _db.child('notifications').child(peerPhone).push().set({
      'senderName': myName,
      'preview': isVideo
          ? '📹 Incoming Video Call...'
          : '📞 Incoming Audio Call...',
      'isCall': true,
      'timestamp': now,
    });

    if (!context.mounted) return;
    final callId = '${myPhone}_${peerPhone}_$now';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CallScreen(
          myPhone: myPhone,
          myName: myName,
          peerPhone: peerPhone,
          peerName: peerName,
          callId: callId,
          isCaller: true,
          isVideo: isVideo,
        ),
      ),
    );
  }

  void _showGlassChatOptions(
      BuildContext context, String peerPhone, String peerName) {
    showGlassDialog(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            peerName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Quick Call or Manage Chat',
            style: TextStyle(color: Colors.grey[300], fontSize: 13),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.withOpacity(0.75),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: Colors.white.withOpacity(0.3)),
                    ),
                  ),
                  onPressed: () => _directCallFromMenu(
                    context,
                    peerPhone: peerPhone,
                    peerName: peerName,
                    isVideo: false,
                  ),
                  icon: const Icon(Icons.call_rounded),
                  label: const Text('Call',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kPrimaryBlue.withOpacity(0.85),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: Colors.white.withOpacity(0.3)),
                    ),
                  ),
                  onPressed: () => _directCallFromMenu(
                    context,
                    peerPhone: peerPhone,
                    peerName: peerName,
                    isVideo: true,
                  ),
                  icon: const Icon(Icons.videocam_rounded),
                  label: const Text('Video',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueGrey.withOpacity(0.45),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: Colors.white.withOpacity(0.3)),
                    ),
                  ),
                  onPressed: () async {
                    Navigator.pop(context);
                    await _db
                        .child('hidden_items')
                        .child(myPhone)
                        .child(peerPhone)
                        .set({
                      'phone': peerPhone,
                      'name': peerName,
                    });
                  },
                  icon: const Text('🫥', style: TextStyle(fontSize: 18)),
                  label: const Text('Hide',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.redAccent.withOpacity(0.85),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () async {
                    Navigator.pop(context);
                    final list = [myPhone, peerPhone]..sort();
                    final chatId = '${list[0]}_${list[1]}';
                    await _db
                        .child('recent_chats')
                        .child(myPhone)
                        .child(peerPhone)
                        .remove();
                    await _db.child('chats').child(chatId).remove();
                  },
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Delete',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return StreamBuilder(
      stream: _db.child('hidden_items').child(myPhone).onValue,
      builder: (context, AsyncSnapshot<DatabaseEvent> hiddenSnap) {
        final hiddenSet = <String>{};
        if (hiddenSnap.hasData && hiddenSnap.data!.snapshot.value != null) {
          final hMap = Map.from(hiddenSnap.data!.snapshot.value as Map);
          hiddenSet.addAll(hMap.keys.map((e) => e.toString()));
        }

        return StreamBuilder(
          stream: _db.child('chat_requests').child(myPhone).onValue,
          builder: (context, AsyncSnapshot<DatabaseEvent> reqSnap) {
            final requests = [];
            if (reqSnap.hasData && reqSnap.data!.snapshot.value != null) {
              final rawReq = Map.from(reqSnap.data!.snapshot.value as Map);
              for (final entry in rawReq.values) {
                requests.add(Map.from(entry as Map));
              }
            }

            return StreamBuilder(
              stream: _db.child('recent_chats').child(myPhone).onValue,
              builder: (context, AsyncSnapshot<DatabaseEvent> snapshot) {
                final chatItems = [];
                if (snapshot.hasData && snapshot.data!.snapshot.value != null) {
                  final raw = Map.from(snapshot.data!.snapshot.value as Map);
                  for (final entry in raw.values) {
                    final m = Map.from(entry as Map);
                    final p = (m['peerPhone'] ?? '').toString();
                    if (!hiddenSet.contains(p)) {
                      chatItems.add(m);
                    }
                  }
                  chatItems.sort((a, b) =>
                      (b['timestamp'] ?? 0).compareTo(a['timestamp'] ?? 0));
                }

                if (requests.isEmpty && chatItems.isEmpty) {
                  return Center(
                    child: Text(
                      'No chats yet.\nGo to Friends to start chatting!',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey[500], fontSize: 15),
                    ),
                  );
                }

                return ListView(
                  children: [
                    if (requests.isNotEmpty) ...[
                      Container(
                        color: isDark ? Colors.blueGrey[900] : Colors.blue[50],
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        child: Text(
                          'Chat Requests (${requests.length})',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: kPrimaryBlue,
                          ),
                        ),
                      ),
                      ...requests.map((r) {
                        final sPhone = r['senderPhone'].toString();
                        final sName = r['senderName'].toString();
                        return Card(
                          margin: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: Colors.orange,
                              child: Text(
                                sName.isNotEmpty ? sName[0].toUpperCase() : '?',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                            title: Text('$sName ($sPhone)',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.check_circle,
                                      color: Colors.green, size: 28),
                                  tooltip: 'Accept',
                                  onPressed: () => _acceptRequest(context, r),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.cancel,
                                      color: Colors.red, size: 28),
                                  tooltip: 'Decline',
                                  onPressed: () => _declineRequest(sPhone),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                      const Divider(thickness: 1.5),
                    ],
                    ...chatItems.map((c) {
                      final peerPhone = (c['peerPhone'] ?? '').toString();
                      final peerName = (c['peerName'] ?? peerPhone).toString();
                      final hasMissedCall = c['missedCall'] == true;
                      final missedVideo = c['missedVideo'] == true;
                      final ts = (c['timestamp'] ?? 0) as int;
                      final timeStr = ts > 0
                          ? DateFormat('hh:mm a')
                              .format(DateTime.fromMillisecondsSinceEpoch(ts))
                          : '';

                      return Column(
                        children: [
                          ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 6),
                            leading: Stack(
                              children: [
                                CircleAvatar(
                                  radius: 24,
                                  backgroundColor: kPrimaryBlue,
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
                                if (hasMissedCall)
                                  Positioned(
                                    right: 0,
                                    top: 0,
                                    child: Container(
                                      width: 13,
                                      height: 13,
                                      decoration: BoxDecoration(
                                        color: Colors.redAccent,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                            color: Colors.white, width: 1.8),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            title: Text(
                              peerName,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                                color: hasMissedCall ? Colors.redAccent : null,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (hasMissedCall) ...[
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(14),
                                    child: BackdropFilter(
                                      filter: ImageFilter.blur(
                                          sigmaX: 10, sigmaY: 10),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: Colors.redAccent
                                              .withOpacity(0.22),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: Colors.redAccent
                                                .withOpacity(0.75),
                                            width: 1.2,
                                          ),
                                        ),
                                        child: Icon(
                                          missedVideo
                                              ? Icons.missed_video_call_rounded
                                              : Icons.phone_missed_rounded,
                                          color: Colors.redAccent,
                                          size: 20,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                ],
                                Text(
                                  timeStr,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: hasMissedCall
                                        ? Colors.redAccent
                                        : Colors.grey[500],
                                    fontWeight: hasMissedCall
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                            onLongPress: () => _showGlassChatOptions(
                                context, peerPhone, peerName),
                            onTap: () {
                              if (hasMissedCall) {
                                _db
                                    .child('recent_chats')
                                    .child(myPhone)
                                    .child(peerPhone)
                                    .update({'missedCall': false});
                              }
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

  void _showGlassFriendOptions(String peerPhone, String peerName) {
    showGlassDialog(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            peerName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Hide from list or permanently delete',
            style: TextStyle(color: Colors.grey[300], fontSize: 13),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueGrey.withOpacity(0.45),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: Colors.white.withOpacity(0.3)),
                    ),
                  ),
                  onPressed: () async {
                    Navigator.pop(context);
                    await _db
                        .child('hidden_items')
                        .child(widget.myPhone)
                        .child(peerPhone)
                        .set({
                      'phone': peerPhone,
                      'name': peerName,
                    });
                  },
                  icon: const Text('🫥', style: TextStyle(fontSize: 18)),
                  label: const Text('Hide',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.redAccent.withOpacity(0.85),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: () async {
                    Navigator.pop(context);
                    final list = [widget.myPhone, peerPhone]..sort();
                    final chatId = '${list[0]}_${list[1]}';
                    await _db
                        .child('deleted_friends')
                        .child(widget.myPhone)
                        .child(peerPhone)
                        .set(true);
                    await _db
                        .child('recent_chats')
                        .child(widget.myPhone)
                        .child(peerPhone)
                        .remove();
                    await _db.child('chats').child(chatId).remove();
                  },
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Delete',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
              fillColor: isDark ? Colors.grey[850] : Colors.grey[200],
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
            stream: _db.child('hidden_items').child(widget.myPhone).onValue,
            builder: (context, AsyncSnapshot<DatabaseEvent> hiddenSnap) {
              final hiddenSet = <String>{};
              if (hiddenSnap.hasData &&
                  hiddenSnap.data!.snapshot.value != null) {
                final hMap = Map.from(hiddenSnap.data!.snapshot.value as Map);
                hiddenSet.addAll(hMap.keys.map((e) => e.toString()));
              }

              return StreamBuilder(
                stream:
                    _db.child('deleted_friends').child(widget.myPhone).onValue,
                builder: (context, AsyncSnapshot<DatabaseEvent> delSnap) {
                  final deletedSet = <String>{};
                  if (delSnap.hasData && delSnap.data!.snapshot.value != null) {
                    final delMap =
                        Map.from(delSnap.data!.snapshot.value as Map);
                    deletedSet.addAll(delMap.keys.map((e) => e.toString()));
                  }

                  return StreamBuilder(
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
                          .where((u) {
                        final p = u['phone'].toString();
                        return p != widget.myPhone &&
                            !deletedSet.contains(p) &&
                            !hiddenSet.contains(p);
                      }).where((u) {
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
                                      color:
                                          isOnline ? Colors.green : Colors.red,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: Colors.white, width: 2),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            title: Text(peerName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)),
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
                                      color: isOnline
                                          ? Colors.green
                                          : Colors.grey),
                                ),
                              ],
                            ),
                            trailing:
                                const Icon(Icons.chat, color: kPrimaryBlue),
                            onLongPress: () =>
                                _showGlassFriendOptions(peerPhone, peerName),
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
                                  fontSize: 15, color: Colors.grey[500])),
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
              subtitle: const Text(
                  'Hidden Chats, Block Number, Hide Number, Notification'),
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
              leading: const Icon(Icons.info_outline, color: kPrimaryBlue),
              title: const Text('About',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Hello Group • Version 2.1.0'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                showGlassDialog(
                  context: context,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircleAvatar(
                        radius: 28,
                        backgroundColor: kPrimaryBlue,
                        child: Icon(Icons.chat_bubble_rounded,
                            color: Colors.white, size: 30),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Hello',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Version 2.1.0',
                        style: TextStyle(
                            color: Colors.lightBlueAccent,
                            fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Hello Group',
                        style: TextStyle(color: Colors.grey[300], fontSize: 15),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: kPrimaryBlue,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: () => Navigator.pop(context),
                          child: const Text('OK'),
                        ),
                      ),
                    ],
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
                showGlassDialog(
                  context: context,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.logout_rounded,
                          color: Colors.redAccent, size: 36),
                      const SizedBox(height: 10),
                      const Text(
                        'Logout?',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'You will need your phone number and PIN to log back in.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey[300]),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Cancel',
                                  style: TextStyle(color: Colors.white70)),
                            ),
                          ),
                          Expanded(
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.redAccent,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () {
                                Navigator.pop(context);
                                onLogout();
                              },
                              child: const Text('Logout'),
                            ),
                          ),
                        ],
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
