// lib/screens/call/incoming_call_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/webrtc_service.dart';
import 'call_screen.dart';

class IncomingCallScreen extends StatefulWidget {
  final String callId;
  final String callerName;
  final String? callerPhoto;
  final String callerUserId;
  final Map<String, dynamic> offerPayload;
  final bool isVideo;

  const IncomingCallScreen({
    super.key,
    required this.callId,
    required this.callerName,
    required this.callerUserId,
    required this.offerPayload,
    required this.isVideo,
    this.callerPhoto,
  });

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  bool _isAnswering = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.15).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    // Vibration rythmique pour simuler sonnerie
    _startRinging();
  }

  void _startRinging() async {
    for (int i = 0; i < 10; i++) {
      if (!mounted) break;
      HapticFeedback.mediumImpact();
      await Future.delayed(const Duration(milliseconds: 800));
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _answer() async {
    if (_isAnswering) return;
    setState(() => _isAnswering = true);
    HapticFeedback.mediumImpact();

    try {
      final service = WebRTCService();
      await service.answerCall(
        callId: widget.callId,
        fromUserId: widget.callerUserId,
        offerPayload: widget.offerPayload,
        isVideo: widget.isVideo,
      );

      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => CallScreen(
              channelName: widget.callId,
              otherUserName: widget.callerName,
              otherUserPhoto: widget.callerPhoto,
              isVideo: widget.isVideo,
              isCaller: false,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _isAnswering = false);
    }
  }

  Future<void> _reject() async {
    HapticFeedback.mediumImpact();
    await WebRTCService().rejectCall(
      callId: widget.callId,
      fromUserId: widget.callerUserId,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0F),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0A0A0F), Color(0xFF0D1B2A), Color(0xFF0A0A0F)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 60),

              // Type d'appel
              Text(
                widget.isVideo
                    ? '📹 Appel vidéo entrant'
                    : '📞 Appel audio entrant',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.6),
                  fontSize: 14,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 48),

              // Avatar avec animation pulse
              ScaleTransition(
                scale: _pulseAnimation,
                child: Container(
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [
                        Color.fromARGB(255, 0, 0, 2),
                        Color.fromARGB(255, 107, 151, 227),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color.fromARGB(
                          255,
                          107,
                          151,
                          227,
                        ).withOpacity(0.5),
                        blurRadius: 50,
                        spreadRadius: 10,
                      ),
                    ],
                  ),
                  child: widget.callerPhoto != null
                      ? ClipOval(
                          child: Image.network(
                            widget.callerPhoto!,
                            fit: BoxFit.cover,
                          ),
                        )
                      : Center(
                          child: Text(
                            widget.callerName.isNotEmpty
                                ? widget.callerName[0].toUpperCase()
                                : '?',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 52,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 28),

              // Nom
              Text(
                widget.callerName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'LinkUp',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.4),
                  fontSize: 14,
                ),
              ),

              const Spacer(),

              // Boutons Refuser / Répondre
              Padding(
                padding: const EdgeInsets.fromLTRB(48, 0, 48, 56),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Refuser
                    _CallActionButton(
                      onTap: _reject,
                      icon: Icons.call_end_rounded,
                      color: const Color(0xFFFF375F),
                      label: 'Refuser',
                    ),

                    // Répondre
                    _CallActionButton(
                      onTap: _isAnswering ? () {} : _answer,
                      icon: widget.isVideo
                          ? Icons.videocam_rounded
                          : Icons.call_rounded,
                      color: const Color(0xFF30D158),
                      label: _isAnswering ? '...' : 'Répondre',
                      isLoading: _isAnswering,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallActionButton extends StatelessWidget {
  final VoidCallback onTap;
  final IconData icon;
  final Color color;
  final String label;
  final bool isLoading;

  const _CallActionButton({
    required this.onTap,
    required this.icon,
    required this.color,
    required this.label,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              boxShadow: [
                BoxShadow(
                  color: color.withOpacity(0.4),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: isLoading
                ? const Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    ),
                  )
                : Icon(icon, color: Colors.white, size: 32),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withOpacity(0.7),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
