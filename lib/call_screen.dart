import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'main.dart';

class CallScreen extends StatefulWidget {
  final String myPhone;
  final String myName;
  final String peerPhone;
  final String peerName;
  final String callId;
  final bool isCaller;
  final bool isVideo;

  const CallScreen({
    super.key,
    required this.myPhone,
    required this.myName,
    required this.peerPhone,
    required this.peerName,
    required this.callId,
    required this.isCaller,
    required this.isVideo,
  });

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;

  bool _muted = false;
  bool _speakerOn = true;
  bool _connected = false;
  int _seconds = 0;
  Timer? _timer;

  final List<StreamSubscription> _subs = [];

  DatabaseReference get _callRef =>
      FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: kDbUrl)
          .ref()
          .child('calls')
          .child(widget.callId);

  @override
  void initState() {
    super.initState();
    _speakerOn = widget.isVideo;
    _initCall();
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _localStream?.dispose();
    _peerConnection?.close();
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    super.dispose();
  }

  Future<void> _initCall() async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();

    final configuration = {
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
        {'urls': 'stun:stun1.l.google.com:19302'},
      ]
    };

    _peerConnection = await createPeerConnection(configuration);

    _localStream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': widget.isVideo
          ? {'facingMode': 'user', 'width': 640, 'height': 480}
          : false,
    });

    _localRenderer.srcObject = _localStream;
    for (final track in _localStream!.getTracks()) {
      await _peerConnection!.addTrack(track, _localStream!);
    }

    await Helper.setSpeakerphoneOn(_speakerOn);

    _peerConnection!.onTrack = (RTCTrackEvent event) {
      if (event.streams.isNotEmpty && mounted) {
        setState(() {
          _remoteRenderer.srcObject = event.streams[0];
          if (!_connected) {
            _connected = true;
            _startCallTimer();
          }
        });
      }
    };

    _peerConnection!.onIceCandidate = (RTCIceCandidate candidate) {
      if (candidate.candidate != null) {
        final target = widget.isCaller ? 'callerCandidates' : 'calleeCandidates';
        _callRef.child(target).push().set({
          'candidate': candidate.candidate,
          'sdpMid': candidate.sdpMid,
          'sdpMLineIndex': candidate.sdpMLineIndex,
        });
      }
    };

    // Listen for remote hangup
    _subs.add(_callRef.child('status').onValue.listen((event) {
      final st = event.snapshot.value?.toString();
      if (st == 'ended' || st == 'rejected') {
        _closeScreen();
      }
    }));

    if (widget.isCaller) {
      await _callRef.set({
        'callId': widget.callId,
        'callerPhone': widget.myPhone,
        'callerName': widget.myName,
        'calleePhone': widget.peerPhone,
        'isVideo': widget.isVideo,
        'status': 'ringing',
        'timestamp': ServerValue.timestamp,
      });

      await FirebaseDatabase.instanceFor(
              app: Firebase.app(), databaseURL: kDbUrl)
          .ref()
          .child('incoming_calls')
          .child(widget.peerPhone)
          .set({
        'callId': widget.callId,
        'callerPhone': widget.myPhone,
        'callerName': widget.myName,
        'isVideo': widget.isVideo,
        'timestamp': ServerValue.timestamp,
      });

      final offer = await _peerConnection!.createOffer();
      await _peerConnection!.setLocalDescription(offer);
      await _callRef.child('offer').set({
        'sdp': offer.sdp,
        'type': offer.type,
      });

      _subs.add(_callRef.child('answer').onValue.listen((event) async {
        if (event.snapshot.value != null) {
          final data = Map.from(event.snapshot.value as Map);
          final desc = await _peerConnection!.getRemoteDescription();
          if (desc == null) {
            await _peerConnection!.setRemoteDescription(
              RTCSessionDescription(data['sdp'], data['type']),
            );
            if (mounted && !_connected) {
              setState(() => _connected = true);
              _startCallTimer();
            }
          }
        }
      }));

      _subs.add(
          _callRef.child('calleeCandidates').onChildAdded.listen((event) async {
        if (event.snapshot.value != null) {
          final d = Map.from(event.snapshot.value as Map);
          await _peerConnection!.addCandidate(
            RTCIceCandidate(d['candidate'], d['sdpMid'], d['sdpMLineIndex']),
          );
        }
      }));
    } else {
      // Callee answering
      await FirebaseDatabase.instanceFor(
              app: Firebase.app(), databaseURL: kDbUrl)
          .ref()
          .child('incoming_calls')
          .child(widget.myPhone)
          .remove();

      await _callRef.update({'status': 'connected'});

      final offerSnap = await _callRef.child('offer').get();
      if (offerSnap.exists && offerSnap.value != null) {
        final d = Map.from(offerSnap.value as Map);
        await _peerConnection!.setRemoteDescription(
          RTCSessionDescription(d['sdp'], d['type']),
        );
        final answer = await _peerConnection!.createAnswer();
        await _peerConnection!.setLocalDescription(answer);
        await _callRef.child('answer').set({
          'sdp': answer.sdp,
          'type': answer.type,
        });
        if (mounted && !_connected) {
          setState(() => _connected = true);
          _startCallTimer();
        }
      }

      _subs.add(
          _callRef.child('callerCandidates').onChildAdded.listen((event) async {
        if (event.snapshot.value != null) {
          final d = Map.from(event.snapshot.value as Map);
          await _peerConnection!.addCandidate(
            RTCIceCandidate(d['candidate'], d['sdpMid'], d['sdpMLineIndex']),
          );
        }
      }));
    }
  }

  void _startCallTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _seconds++);
    });
  }

  Future<void> _endCall() async {
    try {
      await _callRef.update({'status': 'ended'});
      await FirebaseDatabase.instanceFor(
              app: Firebase.app(), databaseURL: kDbUrl)
          .ref()
          .child('incoming_calls')
          .child(widget.isCaller ? widget.peerPhone : widget.myPhone)
          .remove();
    } catch (_) {}
    _closeScreen();
  }

  void _closeScreen() {
    if (mounted && Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    _localStream?.getAudioTracks().forEach((t) => t.enabled = !_muted);
  }

  Future<void> _toggleSpeaker() async {
    setState(() => _speakerOn = !_speakerOn);
    await Helper.setSpeakerphoneOn(_speakerOn);
  }

  Future<void> _switchCamera() async {
    final videoTracks = _localStream?.getVideoTracks() ?? [];
    if (videoTracks.isNotEmpty) {
      await Helper.switchCamera(videoTracks.first);
    }
  }

  String _formatDuration(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0F18),
      body: Stack(
        children: [
          // Background: Remote Video or Ambient Glass Gradient
          if (widget.isVideo)
            Positioned.fill(
              child: RTCVideoView(
                _remoteRenderer,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
              ),
            )
          else
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    colors: [
                      Color(0xFF1A3A63),
                      Color(0xFF0B111C),
                    ],
                    center: Alignment.center,
                    radius: 1.1,
                  ),
                ),
              ),
            ),

          // Top Glass Header Bar
          Positioned(
            top: MediaQuery.of(context).padding.top + 16,
            left: 20,
            right: 20,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.white.withOpacity(0.28)),
                  ),
                  child: Column(
                    children: [
                      Text(
                        widget.peerName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _connected
                            ? _formatDuration(_seconds)
                            : (widget.isCaller ? 'Ringing...' : 'Connecting...'),
                        style: TextStyle(
                          color: _connected
                              ? Colors.greenAccent
                              : Colors.lightBlueAccent,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Center Glass Avatar for Audio Calls
          if (!widget.isVideo)
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(75),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                  child: Container(
                    width: 140,
                    height: 140,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [
                          Colors.lightBlueAccent.withOpacity(0.32),
                          Colors.white.withOpacity(0.08),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.45),
                        width: 2,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      widget.peerName.isNotEmpty
                          ? widget.peerName[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 54,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // Local Picture-in-Picture Glass Video Window
          if (widget.isVideo)
            Positioned(
              right: 20,
              bottom: 130,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 112,
                  height: 156,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.45),
                      width: 1.5,
                    ),
                  ),
                  child: RTCVideoView(
                    _localRenderer,
                    mirror: true,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  ),
                ),
              ),
            ),

          // Bottom Frosted Glass Control Dock
          Positioned(
            left: 22,
            right: 22,
            bottom: 30,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(36),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141B26).withOpacity(0.75),
                    borderRadius: BorderRadius.circular(36),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.25),
                      width: 1.4,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _glassControlBtn(
                        icon: _muted ? Icons.mic_off : Icons.mic,
                        active: _muted,
                        onTap: _toggleMute,
                      ),
                      _glassControlBtn(
                        icon: _speakerOn
                            ? Icons.volume_up_rounded
                            : Icons.phone_in_talk_rounded,
                        active: _speakerOn,
                        onTap: _toggleSpeaker,
                      ),
                      if (widget.isVideo)
                        _glassControlBtn(
                          icon: Icons.cameraswitch_rounded,
                          active: false,
                          onTap: _switchCamera,
                        ),
                      GestureDetector(
                        onTap: _endCall,
                        child: Container(
                          width: 58,
                          height: 58,
                          decoration: const BoxDecoration(
                            color: Colors.redAccent,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.call_end_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _glassControlBtn({
    required IconData icon,
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active
              ? Colors.white.withOpacity(0.85)
              : Colors.white.withOpacity(0.14),
          border: Border.all(color: Colors.white.withOpacity(0.3)),
        ),
        child: Icon(
          icon,
          color: active ? Colors.black87 : Colors.white,
          size: 24,
        ),
      ),
    );
  }
}
