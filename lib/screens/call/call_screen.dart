import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:async';

class CallScreen extends StatefulWidget {
  final String channelName;
  final String otherUserName;
  final String? otherUserPhoto;
  final bool isVideo;
  final bool isCaller;

  const CallScreen({
    super.key,
    required this.channelName,
    required this.otherUserName,
    this.otherUserPhoto,
    required this.isVideo,
    required this.isCaller,
  });

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  bool _isMuted = false;
  bool _isSpeaker = true;
  Timer? _callTimer;
  int _callDuration = 0;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _callTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _callDuration++);
    });
  }

  String get _formattedDuration {
    final m = (_callDuration ~/ 60).toString().padLeft(2, '0');
    final s = (_callDuration % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _callTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0F),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color(0xFF0A0A0F), Color(0xFF1A1A2E), Color(0xFF0A0A0F)],
          ),
        ),
        child: SafeArea(
          child: Column(children: [
            const SizedBox(height: 60),
            Container(
              width: 120, height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [Color.fromARGB(255, 0, 0, 2), Color.fromARGB(255, 107, 151, 227)],
                ),
                boxShadow: [BoxShadow(color: const Color.fromARGB(255, 107, 151, 227).withOpacity(0.4), blurRadius: 40, spreadRadius: 4)],
              ),
              child: widget.otherUserPhoto != null
                  ? ClipOval(child: Image.network(widget.otherUserPhoto!, fit: BoxFit.cover))
                  : Center(child: Text(
                      widget.otherUserName.isNotEmpty ? widget.otherUserName[0].toUpperCase() : '?',
                      style: const TextStyle(color: Colors.white, fontSize: 48, fontWeight: FontWeight.w700),
                    )),
            ),
            const SizedBox(height: 24),
            Text(widget.otherUserName, style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(_formattedDuration, style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 16)),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 48),
              child: Column(children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  _ControlButton(
                    icon: _isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                    label: _isMuted ? 'Activé' : 'Muet',
                    onTap: () { HapticFeedback.lightImpact(); setState(() => _isMuted = !_isMuted); },
                    active: _isMuted,
                  ),
                  _ControlButton(
                    icon: _isSpeaker ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                    label: _isSpeaker ? 'HP' : 'Oreillette',
                    onTap: () { HapticFeedback.lightImpact(); setState(() => _isSpeaker = !_isSpeaker); },
                    active: !_isSpeaker,
                  ),
                  if (widget.isVideo)
                    _ControlButton(icon: Icons.videocam_rounded, label: 'Caméra', onTap: () {}),
                ]),
                const SizedBox(height: 32),
                GestureDetector(
                  onTap: () { HapticFeedback.mediumImpact(); Navigator.pop(context); },
                  child: Container(
                    width: 72, height: 72,
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFFF375F)),
                    child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 32),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  const _ControlButton({required this.icon, required this.label, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 56, height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? Colors.white.withOpacity(0.3) : Colors.white.withOpacity(0.12),
          ),
          child: Icon(icon, color: Colors.white, size: 24),
        ),
        const SizedBox(height: 6),
        Text(label, style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 11)),
      ]),
    );
  }
}
