import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'main.dart';
import 'tabs.dart';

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
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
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
        final data = Map.from(snap.value as Map);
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
    final img = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 50,
      maxWidth: 400,
    );
    if (img == null) return;
    final bytes = await img.readAsBytes();
    setState(() => _photoBase64 = base64Encode(bytes));
  }

  Future<void> _save() async {
    final newName = _nameCtrl.text.trim();
    if (newName.isEmpty) return;
    setState(() => _saving = true);
    try {
      await _db.child('users').child(widget.myPhone).update({
        'name': newName,
        'photoBase64': _photoBase64,
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_name', newName);
      if (!mounted) return;
      Navigator.pop(context, newName);
    } catch (_) {}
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
                                    fontSize: 40, color: Colors.white),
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
                    label: Text(_saving ? 'සුරකිමින්...' : 'Save කරන්න'),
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

  Future<void> _blockNumber() async {
    final num = _blockCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (num.length < 9 || num == widget.myPhone) return;
    _blockCtrl.clear();
    await _db.child('blocked').child(widget.myPhone).child(num).set(true);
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
                  title: const Text('Hide Number'),
                  subtitle:
                      const Text('යාළුවන්ට ඔබේ Phone Number එක නොපෙන්වයි'),
                  value: _hideNumber,
                  onChanged: (val) async {
                    setState(() => _hideNumber = val);
                    await _db
                        .child('users')
                        .child(widget.myPhone)
                        .update({'hideNumber': val});
                  },
                ),
                const Divider(),
                SwitchListTile(
                  activeColor: const Color(0xFF008069),
                  secondary: const Icon(Icons.notifications_active,
                      color: Color(0xFF008069)),
                  title: const Text('Notification'),
                  subtitle: const Text('නව පණිවිඩ පැමිණි විට දැනුම් දෙන්න'),
                  value: _notifications,
                  onChanged: (val) async {
                    setState(() => _notifications = val);
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setBool('notif_enabled', val);
                  },
                ),
                const Divider(),
                const SizedBox(height: 10),
                const Text('Block Number',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _blockCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          hintText: '07XXXXXXXX',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(80, 52),
                      ),
                      onPressed: _blockNumber,
                      child: const Text('Block'),
                    ),
                  ],
                ),
                StreamBuilder(
                  stream: _db.child('blocked').child(widget.myPhone).onValue,
                  builder: (context, AsyncSnapshot<DatabaseEvent> snap) {
                    if (!snap.hasData || snap.data!.snapshot.value == null) {
                      return const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Text('Block කළ අංක නැත.'),
                      );
                    }
                    final map = Map.from(snap.data!.snapshot.value as Map);
                    return Column(
                      children: map.keys.map((k) {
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
