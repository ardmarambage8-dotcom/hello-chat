import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'main.dart';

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
      _showMsg('Please enter a valid phone number.');
      return;
    }
    if (pin.length < 4) {
      _showMsg('Please enter a 4-digit PIN.');
      return;
    }
    if (_isRegister && name.isEmpty) {
      _showMsg('Please enter your name.');
      return;
    }

    setState(() => _busy = true);
    try {
      final userRef = _db.child('users').child(phone);
      final snap = await userRef.get();

      if (_isRegister) {
        if (snap.exists) {
          _showMsg('Phone number already registered. Please Login.');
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
          _showMsg('Account not found. Please Register first.');
          setState(() => _busy = false);
          return;
        }
        final data = Map.from(snap.value as Map);
        if (data['pin'] != pin) {
          _showMsg('Incorrect PIN!');
          setState(() => _busy = false);
          return;
        }
        await userRef.update({'online': true});
        await _saveAndEnter(phone, data['name'] ?? phone);
      }
    } catch (e) {
      _showMsg('Error: $e');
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? kDarkBrownBg : kLightBrownBg,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Card(
            elevation: 4,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircleAvatar(
                    radius: 36,
                    backgroundColor: kPrimaryBlue,
                    child: Icon(Icons.chat_bubble_rounded,
                        size: 38, color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Hello',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: kPrimaryBlue,
                    ),
                  ),
                  Text(
                    _isRegister ? 'Create a new account' : 'Sign in to continue',
                    style: TextStyle(
                        color: isDark ? Colors.grey[300] : Colors.grey[700]),
                  ),
                  const SizedBox(height: 20),
                  if (_isRegister) ...[
                    TextField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Your Name',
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
                      labelText: 'Phone Number (07XXXXXXXX)',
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
                      labelText: '4-Digit Secret PIN',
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
                        backgroundColor: kPrimaryBlue,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const CircularProgressIndicator(color: Colors.white)
                          : Text(
                              _isRegister ? 'Register' : 'Login',
                              style: const TextStyle(fontSize: 16),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => setState(() => _isRegister = !_isRegister),
                    child: Text(
                      _isRegister
                          ? 'Already have an account? Login'
                          : 'New user? Create an account',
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF1565C0) : kPrimaryBlue,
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
                        backgroundColor: kPrimaryBlue,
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
                          backgroundColor: Colors.blue[700],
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
                    label: const Text('Remove Profile Photo',
                        style: TextStyle(color: Colors.red)),
                  ),
                const SizedBox(height: 24),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nickname',
                    prefixIcon: Icon(Icons.person),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kPrimaryBlue,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.save),
                    label: Text(_saving ? 'Saving...' : 'Save Changes'),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF1565C0) : kPrimaryBlue,
        foregroundColor: Colors.white,
        title: const Text('Chat Settings'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SwitchListTile(
                  activeColor: kPrimaryBlue,
                  secondary:
                      const Icon(Icons.visibility_off, color: kPrimaryBlue),
                  title: const Text('Hide Number',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle:
                      const Text('Hide your phone number from other users'),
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
                  activeColor: kPrimaryBlue,
                  secondary: const Icon(Icons.notifications_active,
                      color: kPrimaryBlue),
                  title: const Text('Notifications',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Alert when new messages arrive'),
                  value: _notifications,
                  onChanged: (val) async {
                    setState(() => _notifications = val);
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setBool('notif_enabled', val);
                  },
                ),
                const Divider(),
                const SizedBox(height: 10),
                const Row(
                  children: [
                    Text('🫥', style: TextStyle(fontSize: 18)),
                    SizedBox(width: 8),
                    Text('Hidden Chats & Friends',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold)),
                  ],
                ),
                StreamBuilder(
                  stream:
                      _db.child('hidden_items').child(widget.myPhone).onValue,
                  builder: (context, AsyncSnapshot<DatabaseEvent> snap) {
                    if (!snap.hasData || snap.data!.snapshot.value == null) {
                      return const Padding(
                        padding: EdgeInsets.only(top: 8, bottom: 8),
                        child: Text('No hidden chats or friends.'),
                      );
                    }
                    final map = Map.from(snap.data!.snapshot.value as Map);
                    return Column(
                      children: map.entries.map((e) {
                        final phone = e.key.toString();
                        final val = e.value is Map
                            ? Map.from(e.value as Map)
                            : {'name': phone};
                        final name = (val['name'] ?? phone).toString();
                        return ListTile(
                          leading: const Text('🫥',
                              style: TextStyle(fontSize: 22)),
                          title: Text(name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text(phone),
                          trailing: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: kPrimaryBlue,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () => _db
                                .child('hidden_items')
                                .child(widget.myPhone)
                                .child(phone)
                                .remove(),
                            child: const Text('Unhide'),
                          ),
                        );
                      }).toList(),
                    );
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
                        child: Text('No blocked numbers.'),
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
