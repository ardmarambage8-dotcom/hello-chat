import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import 'package:intl/intl.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:audioplayers/audioplayers.dart';
import 'main.dart';
import 'glass_widgets.dart';
import 'call_screen.dart';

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
  final FlutterSoundRecorder _recorder = FlutterSoundRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();

  bool _recorderReady = false;
  bool _uploading = false;
  bool _hasText = false;
  bool _isRecording = false;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  String? _playingMsgId;

  DatabaseReference get _db =>
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: kDbUrl)
          .ref();

  String get _chatId {
    final list = [widget.myPhone, widget.peerPhone]..sort();
    return '${list[0]}_${list[1]}';
  }

  @override
  void initState() {
    super.initState();
    _initRecorder();
    _msgCtrl.addListener(() {
      final has = _msgCtrl.text.trim().isNotEmpty;
      if (has != _hasText) {
        setState(() => _hasText = has);
      }
    });
    _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingMsgId = null);
    });
  }

  Future<void> _initRecorder() async {
    try {
      await _recorder.openRecorder();
      _recorderReady = true;
    } catch (e) {
      debugPrint('Recorder init error: $e');
    }
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    if (_recorderReady) {
      _recorder.closeRecorder();
    }
    _audioPlayer.dispose();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _startCall({required bool isVideo}) {
    final callId =
        '${widget.myPhone}_${widget.peerPhone}_${DateTime.now().millisecondsSinceEpoch}';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CallScreen(
          myPhone: widget.myPhone,
          myName: widget.myName,
          peerPhone: widget.peerPhone,
          peerName: widget.peerName,
          callId: callId,
          isCaller: true,
          isVideo: isVideo,
        ),
      ),
    );
  }

  Future<void> _sendMessage({
    required String type,
    String? text,
    String? fileBase64,
    String? fileName,
    int? durationSec,
  }) async {
    final blockedByPeer = await _db
        .child('blocked')
        .child(widget.peerPhone)
        .child(widget.myPhone)
        .get();
    if (blockedByPeer.exists) {
      _snack('You are blocked by this user.');
      return;
    }
    final blockedByMe = await _db
        .child('blocked')
        .child(widget.myPhone)
        .child(widget.peerPhone)
        .get();
    if (blockedByMe.exists) {
      _snack('You blocked this number. Unblock in Chat Settings.');
      return;
    }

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
      'duration': durationSec ?? 0,
      'timestamp': now,
    });

    final preview = type == 'text'
        ? (text ?? '')
        : (type == 'image'
            ? 'Photo'
            : (type == 'voice'
                ? 'Voice message (${durationSec ?? 0}s)'
                : 'PDF: $fileName'));

    await _db
        .child('deleted_friends')
        .child(widget.peerPhone)
        .child(widget.myPhone)
        .remove();
    await _db
        .child('hidden_items')
        .child(widget.peerPhone)
        .child(widget.myPhone)
        .remove();

    final acceptedSnap = await _db
        .child('recent_chats')
        .child(widget.peerPhone)
        .child(widget.myPhone)
        .get();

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

    if (acceptedSnap.exists) {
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
    } else {
      await _db
          .child('chat_requests')
          .child(widget.peerPhone)
          .child(widget.myPhone)
          .set({
        'senderPhone': widget.myPhone,
        'senderName': widget.myName,
        'preview': preview,
        'timestamp': now,
      });

      await _db.child('notifications').child(widget.peerPhone).push().set({
        'senderName': 'New Chat Request',
        'preview': '${widget.myName}: $preview',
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

  Future<void> _startRecording() async {
    try {
      if (!_recorderReady) {
        await _initRecorder();
      }
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.aac';
      await _recorder.startRecorder(
        toFile: path,
        codec: Codec.aacADTS,
        bitRate: 32000,
        sampleRate: 16000,
      );
      setState(() {
        _isRecording = true;
        _recordSeconds = 0;
      });
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() => _recordSeconds++);
        if (_recordSeconds >= 60) {
          _stopAndSendRecording();
        }
      });
    } catch (e) {
      _snack('Please allow Microphone permission in App Settings.');
    }
  }

  Future<void> _cancelRecording() async {
    _recordTimer?.cancel();
    await _recorder.stopRecorder();
    if (mounted) {
      setState(() {
        _isRecording = false;
        _recordSeconds = 0;
      });
    }
  }

  Future<void> _stopAndSendRecording() async {
    _recordTimer?.cancel();
    final dur = _recordSeconds > 0 ? _recordSeconds : 1;
    final path = await _recorder.stopRecorder();
    if (mounted) {
      setState(() {
        _isRecording = false;
        _recordSeconds = 0;
      });
    }
    if (path == null) return;

    setState(() => _uploading = true);
    try {
      final file = File(path);
      final bytes = await file.readAsBytes();
      if (bytes.length > 2500000) {
        _snack('Voice message is too long.');
      } else {
        final b64 = base64Encode(bytes);
        await _sendMessage(
          type: 'voice',
          fileBase64: b64,
          fileName: 'voice.aac',
          durationSec: dur,
        );
      }
    } catch (e) {
      _snack('Failed to send voice: $e');
    }
    if (mounted) setState(() => _uploading = false);
  }

  Future<void> _togglePlayVoice(String msgId, String b64) async {
    try {
      if (_playingMsgId == msgId) {
        await _audioPlayer.stop();
        setState(() => _playingMsgId = null);
      } else {
        await _audioPlayer.stop();
        final bytes = base64Decode(b64);
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/play_$msgId.aac');
        await file.writeAsBytes(bytes);
        setState(() => _playingMsgId = msgId);
        await _audioPlayer.play(DeviceFileSource(file.path));
      }
    } catch (e) {
      _snack('Cannot play voice: $e');
      setState(() => _playingMsgId = null);
    }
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
        _snack('Photo is too large (must be under 2.5MB).');
      } else {
        final b64 = base64Encode(bytes);
        await _sendMessage(
          type: 'image',
          fileBase64: b64,
          fileName: image.name,
        );
      }
    } catch (e) {
      _snack('Failed to send photo: $e');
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
        _snack('PDF must be smaller than 3.5MB.');
      } else {
        final b64 = base64Encode(bytes);
        await _sendMessage(
          type: 'pdf',
          fileBase64: b64,
          fileName: result.files.single.name,
        );
      }
    } catch (e) {
      _snack('Failed to send PDF: $e');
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
      _snack('Cannot open PDF: $e');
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

  void _confirmDeleteMessage(String msgId) {
    showGlassDialog(
      context: context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.delete_outline_rounded,
              color: Colors.redAccent, size: 36),
          const SizedBox(height: 10),
          const Text(
            'Delete Message?',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Do you want to delete this message?',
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
                    _db.child('chats').child(_chatId).child(msgId).remove();
                    Navigator.pop(context);
                  },
                  child: const Text('Delete'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  String _formatDur(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? kDarkBrownBg : kLightBrownBg,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF1565C0) : kPrimaryBlue,
        foregroundColor: Colors.white,
        title: StreamBuilder(
          stream: _db.child('users').child(widget.peerPhone).onValue,
          builder: (context, AsyncSnapshot<DatabaseEvent> snap) {
            bool online = false;
            bool hideNum = false;
            String liveName = widget.peerName;
            if (snap.hasData && snap.data!.snapshot.value != null) {
              final d = Map.from(snap.data!.snapshot.value as Map);
              online = d['online'] == true;
              hideNum = d['hideNumber'] == true;
              if (d['name'] != null) {
                liveName = d['name'].toString();
              }
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(liveName, style: const TextStyle(fontSize: 18)),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.only(right: 5),
                      decoration: BoxDecoration(
                        color: online ? Colors.greenAccent : Colors.redAccent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Text(
                      online
                          ? 'Online'
                          : (hideNum
                              ? 'Hidden Number'
                              : 'Offline - ${widget.peerPhone}'),
                      style:
                          const TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.call_rounded),
            tooltip: 'Audio Call',
            onPressed: () => _startCall(isVideo: false),
          ),
          IconButton(
            icon: const Icon(Icons.videocam_rounded),
            tooltip: 'Video Call',
            onPressed: () => _startCall(isVideo: true),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_uploading) const LinearProgressIndicator(),
          Expanded(
            child: StreamBuilder(
              stream: _db
                  .child('chats')
                  .child(_chatId)
                  .orderByChild('timestamp')
                  .onValue,
              builder: (context, AsyncSnapshot<DatabaseEvent> snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final raw = snapshot.data!.snapshot.value;
                if (raw == null) {
                  return const Center(
                    child: Text('Send a message or voice note to start!'),
                  );
                }
                final map = Map.from(raw as Map);
                final messages = map.values
                    .map((e) => Map.from(e as Map))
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
                    final msgId = (m['id'] ?? '').toString();
                    final isMe = m['sender'] == widget.myPhone;
                    final type = m['type'] ?? 'text';
                    final ts = m['timestamp'] ?? 0;
                    final timeStr = DateFormat('hh:mm a')
                        .format(DateTime.fromMillisecondsSinceEpoch(ts));

                    final bubbleColor = isMe
                        ? (isDark ? kDarkBlueBubble : kLightBlueBubble)
                        : (isDark ? const Color(0xFF2B2B30) : Colors.white);

                    final isPlaying = _playingMsgId == msgId;

                    return Align(
                      alignment:
                          isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: GestureDetector(
                        onLongPress: () => _confirmDeleteMessage(msgId),
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.all(10),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.75,
                          ),
                          decoration: BoxDecoration(
                            color: bubbleColor,
                            borderRadius: BorderRadius.circular(14),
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
                                  style: TextStyle(
                                    fontSize: 16,
                                    color:
                                        isDark ? Colors.white : Colors.black87,
                                  ),
                                ),
                              if (type == 'voice')
                                InkWell(
                                  onTap: () => _togglePlayVoice(
                                      msgId, m['fileBase64'] ?? ''),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      CircleAvatar(
                                        radius: 18,
                                        backgroundColor: kPrimaryBlue,
                                        child: Icon(
                                          isPlaying
                                              ? Icons.stop
                                              : Icons.play_arrow,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            isPlaying
                                                ? 'Playing voice...'
                                                : 'Voice Message',
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: isDark
                                                  ? Colors.white
                                                  : Colors.black87,
                                            ),
                                          ),
                                          Text(
                                            _formatDur(
                                                (m['duration'] ?? 0) as int),
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: isDark
                                                  ? Colors.white70
                                                  : Colors.grey[700],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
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
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            decoration:
                                                TextDecoration.underline,
                                            color: isDark
                                                ? Colors.white
                                                : Colors.black87,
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
                                    fontSize: 10,
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.grey[600]),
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
            color: isDark ? const Color(0xFF1A1D24) : const Color(0xFFF7F2EC),
            child: _isRecording
                ? Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.red),
                        tooltip: 'Cancel Recording',
                        onPressed: _cancelRecording,
                      ),
                      const Icon(Icons.mic, color: Colors.red),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Recording... ${_formatDur(_recordSeconds)}',
                          style: const TextStyle(
                            color: Colors.red,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      CircleAvatar(
                        backgroundColor: Colors.red,
                        child: IconButton(
                          icon: const Icon(Icons.send, color: Colors.white),
                          tooltip: 'Send Voice',
                          onPressed: _stopAndSendRecording,
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.photo, color: kPrimaryBlue),
                        tooltip: 'Send Photo',
                        onPressed: _uploading ? null : _pickAndSendPhoto,
                      ),
                      IconButton(
                        icon: const Icon(Icons.picture_as_pdf,
                            color: Colors.red),
                        tooltip: 'Send PDF',
                        onPressed: _uploading ? null : _pickAndSendPdf,
                      ),
                      Expanded(
                        child: TextField(
                          controller: _msgCtrl,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _sendText(),
                          decoration: InputDecoration(
                            hintText: 'Type a message...',
                            filled: true,
                            fillColor: isDark
                                ? const Color(0xFF2B2F3A)
                                : Colors.white,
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
                        backgroundColor: kPrimaryBlue,
                        child: IconButton(
                          icon: Icon(
                            _hasText ? Icons.send : Icons.mic,
                            color: Colors.white,
                          ),
                          tooltip: _hasText ? 'Send' : 'Record Voice',
                          onPressed: _uploading
                              ? null
                              : (_hasText ? _sendText : _startRecording),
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
