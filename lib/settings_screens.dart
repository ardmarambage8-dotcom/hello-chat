import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'main.dart';

class AccountSettingsScreen extends StatefulWidget {
  final String myPhone;
  final String initialName;

  const AccountSettingsScreen({
    super.key,
    required this.myPhone,
    required this.initialName,
  });

  @override
  State<AccountSettingsScreen> createState() => _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends State<AccountSettingsScreen> {
  final _nameCtrl = TextEditingController();
  String _photoBase64 = '';
  bool _loading = true;
  bool _saving = false;

  DatabaseReference get _db =>
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: kDbUrl)
          .ref();

  @override
  void initState() {
    super.initState();
    _nameCtrl.text = widget.initialName;
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final snap = await _db.child('users').child(widget.myPhone).get();
      if (snap.exists && snap.value != null) {
        final d = Map.from(snap.value as Map);
        setState(() {
          _nameCtrl.text = (d['name'] ?? widget.initialName).toString();
          _photoBase64 = (d['photoBase64'] ?? '').toString();
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final XFile? img = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 50,
      maxWidth: 400,
    );
    if (img == null) return;
    final bytes = await img.readAsBytes();
    setState(() {
      _photoBase64 = base64Encode(bytes);
    });
  }

  Future<void> _save() async {
    final newName = _nameCtrl.text.trim();
    if (newName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nickname එක හිස්ව තැබිය නොහැක.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await _db.child('users').child(widget.myPhone).update({
        'name': newName,
        'photoBase64': _photoBase64,
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_name', newName);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account විස්තර සුරැකුණා!')),
      );
      Navigator.pop(context, newName);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('දෝෂයකි: $e')));
      }
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF008069),
        foregroundColor: Colors.white,
        title: const Text('Account Settings'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Center(
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 56,
                        backgroundColor: const Color(0xFF008069),
                        backgroundImage: _photoBase64.isNotEmpty
                            ? MemoryImage(base64Decode(_photoBase64))
                            : null,
                        child: _photoBase64.isEmpty
                            ? Text(
                                _nameCtrl.text.isNotEmpty
                                    ? _nameCtrl.text[0].toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                  fontSize: 40,
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              )
                            : null,
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: CircleAvatar(
                          backgroundColor: const Color(0xFF128C7E),
                          child: IconButton(
                            icon: const Icon(Icons.camera_alt,
                                color: Colors.white, size: 20),
                            onPressed: _pickPhoto,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_photoBase64.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => setState(() => _photoBase64 = ''),
                    icon: const Icon(Icons.delete, color: Colors.red),
                    label: const Text('Profile Photo ඉවත් කරන්න',
                        style: TextStyle(color: Colors.red)),
                  ),
                const SizedBox(height: 24),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nickname (පෙන්වන නම)',
                    prefixIcon: Icon(Icons.person),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  initialValue: widget.myPhone,
                  readOnly: true,
                  decoration: const InputDecoration(
                    labelText: 'Phone Number (වෙනස් කළ නොහැක)',
                    prefixIcon: Icon(Icons.phone),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF008069),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.save),
                    label: Text(
                      _saving ? 'සුරකිමින් පවතී...' : 'වෙනස්කම් Save කරන්න',
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class ChatSettingsScreen extends StatefulWidget {
  final String myPhone;
  const ChatSettingsScreen({super.key, required this.myPhone});

  @override
  State<ChatSettingsScreen> createState() => _ChatSettingsScreenState();
}

class _ChatSettingsScreenState extends State<ChatSettingsScreen> {
  final _blockCtrl = TextEditingController();
  bool _hideNumber = false;
  bool _notifications = true;
  bool _loading = true;

  DatabaseReference get _db =>
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: kDbUrl)
          .ref();

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _notifications = prefs.getBool('notif_enabled') ?? true;
    try {
      final snap = await _db.child('users').child(widget.myPhone).get();
      if (snap.exists && snap.value != null) {
        final d = Map.from(snap.value as Map);
        _hideNumber = d['hideNumber'] == true;
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _toggleHideNumber(bool val) async {
    setState(() => _hideNumber = val);
    await _db
        .child('users')
        .child(widget.myPhone)
        .update({'hideNumber': val});
  }

  Future<void> _toggleNotifications(bool val) async {
    setState(() => _notifications = val);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notif_enabled', val);
  }

  Future<void> _blockNumber() async {
    final num = _blockCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (num.length < 9 || num == widget.myPhone) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('නිවැරදි Phone Number එකක් ඇතුළත් කරන්න.')),
      );
      return;
    }
    _blockCtrl.clear();
    await _db.child('blocked').child(widget.myPhone).child(num).set(true);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$num අංකය Block කරන ලදී.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF008069),
        foregroundColor: Colors.white,
        title: const Text('Chat Settings'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SwitchListTile(
                  activeColor: const Color(0xFF008069),
                  secondary: const Icon(Icons.visibility_off,
                      color: Color(0xFF008069)),
                  title: const Text('Hide Number (අංකය සඟවන්න)',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle:
                      const Text('යාළුවන්ට ඔබේ Phone Number එක නොපෙන්වයි'),
                  value: _hideNumber,
                  onChanged: _toggleHideNumber,
                ),
                const Divider(),
                SwitchListTile(
                  activeColor: const Color(0xFF008069),
                  secondary: const Icon(Icons.notifications_active,
                      color: Color(0xFF008069)),
                  title: const Text('Notifications (පණිවිඩ දැනුම්දීම්)',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('නව පණිවිඩ පැමිණි විට දැනුම් දෙන්න'),
                  value: _notifications,
                  onChanged: _toggleNotifications,
                ),
                const Divider(),
                const SizedBox(height: 12),
                const Text(
                  'Block Number (අංක අවහිර කිරීම)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _blockCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          hintText: 'Block කළ යුතු අංකය (07XXXXXXXX)',
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(80, 48),
                      ),
                      onPressed: _blockNumber,
                      child: const Text('Block'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'Block කළ අංක ලැයිස්තුව:',
                  style: TextStyle(color: Colors.grey),
                ),
                StreamBuilder(
                  stream: _db.child('blocked').child(widget.myPhone).onValue,
                  builder: (context, AsyncSnapshot<DatabaseEvent> snap) {
                    if (!snap.hasData || snap.data!.snapshot.value == null) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Block කළ අංක කිසිවක් නැත.'),
                      );
                    }
                    final map = Map.from(snap.data!.snapshot.value as Map);
                    final keys = map.keys.toList();
                    return Column(
                      children: keys.map((k) {
                        return ListTile(
                          leading: const Icon(Icons.block, color: Colors.red),
                          title: Text(k.toString()),
                          trailing: TextButton(
                            onPressed: () => _db
                                .child('blocked')
                                .child(widget.myPhone)
                                .child(k.toString())
                                .remove(),
                            child: const Text('Unblock'),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
    );
  }
}
