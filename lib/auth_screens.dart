import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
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
