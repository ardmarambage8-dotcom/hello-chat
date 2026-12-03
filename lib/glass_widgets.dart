import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';

Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required Widget child,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: Colors.black.withOpacity(0.45),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, anim1, anim2) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 26),
          child: Material(
            color: Colors.transparent,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: Container(
                  padding: const EdgeInsets.all(22),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        const Color(0xFF1A2230).withOpacity(0.84),
                        const Color(0xFF10151E).withOpacity(0.90),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.28),
                      width: 1.4,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.45),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (ctx, anim, _, widget) {
      return Transform.scale(
        scale: 0.92 + (0.08 * anim.value),
        child: Opacity(opacity: anim.value, child: widget),
      );
    },
  );
}

class EdgeIncomingCallPill extends StatefulWidget {
  final String callerName;
  final bool isVideo;
  final VoidCallback onAnswer;
  final VoidCallback onReject;

  const EdgeIncomingCallPill({
    super.key,
    required this.callerName,
    required this.isVideo,
    required this.onAnswer,
    required this.onReject,
  });

  @override
  State<EdgeIncomingCallPill> createState() => _EdgeIncomingCallPillState();
}

class _EdgeIncomingCallPillState extends State<EdgeIncomingCallPill>
    with SingleTickerProviderStateMixin {
  late AnimationController _shakeCtrl;
  double _dragX = 0.0;

  @override
  void initState() {
    super.initState();
    _shakeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _shakeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Partially peeking from the right edge (24px tucked outside right edge)
    // Drag LEFT (negative dx) to pull out & Answer; Drag RIGHT (positive dx) to push away & Cut
    final baseRightOffset = -26.0 - _dragX;

    return Positioned(
      top: MediaQuery.of(context).padding.top + 10,
      right: baseRightOffset.clamp(-180.0, 40.0),
      child: GestureDetector(
        onHorizontalDragUpdate: (details) {
          setState(() {
            _dragX += details.delta.dx;
          });
        },
        onHorizontalDragEnd: (details) {
          if (_dragX <= -48) {
            // Pulled inward -> Answer call
            widget.onAnswer();
          } else if (_dragX >= 42) {
            // Pushed outward off edge -> Cut/Reject call
            widget.onReject();
          } else {
            setState(() => _dragX = 0.0);
          }
        },
        onTap: widget.onAnswer,
        child: Material(
          color: Colors.transparent,
          child: ClipRRect(
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(34),
              right: Radius.circular(20),
            ),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                height: 62,
                padding: const EdgeInsets.only(left: 14, right: 34),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      const Color(0xFF1565C0).withOpacity(0.85),
                      const Color(0xFF0D1B2A).withOpacity(0.92),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(34),
                    right: Radius.circular(20),
                  ),
                  border: Border.all(
                    color: Colors.lightBlueAccent.withOpacity(0.65),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.lightBlueAccent.withOpacity(0.35),
                      blurRadius: 18,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedBuilder(
                      animation: _shakeCtrl,
                      builder: (_, child) {
                        final angle =
                            math.sin(_shakeCtrl.value * math.pi * 2) * 0.28;
                        return Transform.rotate(angle: angle, child: child);
                      },
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.greenAccent.shade700,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.greenAccent.withOpacity(0.45),
                              blurRadius: 10,
                            )
                          ],
                        ),
                        child: Icon(
                          widget.isVideo
                              ? Icons.videocam_rounded
                              : Icons.call_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.callerName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          widget.isVideo
                              ? '← Pull for Video • Push →'
                              : '← Pull to Answer • Push →',
                          style: TextStyle(
                            color: Colors.lightBlueAccent.shade100,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
