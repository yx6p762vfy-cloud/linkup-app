import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:math' as math;
import 'dart:ui';

class RadialMenuButton extends StatefulWidget {
  final VoidCallback onCamera;
  final VoidCallback onFeed;
  final VoidCallback onConversations;
  final VoidCallback onVideos;
  final VoidCallback onProfile;
  final VoidCallback onNewPost;
  final String? userPhotoUrl;

  const RadialMenuButton({
    super.key,
    required this.onCamera,
    required this.onFeed,
    required this.onConversations,
    required this.onVideos,
    required this.onProfile,
    required this.onNewPost,
    this.userPhotoUrl,
  });

  @override
  RadialMenuButtonState createState() => RadialMenuButtonState();
}

class RadialMenuButtonState extends State<RadialMenuButton>
    with SingleTickerProviderStateMixin {
  bool _isOpen = false;
  late AnimationController _controller;
  late Animation<double> _expandAnim;
  late Animation<double> _fadeAnim;
  late Animation<double> _overlayAnim;
  late Animation<double> _scaleBtn;
  late Animation<double> _rotateBtn;

  static const List<_ItemDef> _defs = [
    _ItemDef(icon: Icons.camera_alt_rounded, label: 'Caméra', angle: 100),
    _ItemDef(icon: Icons.home_rounded, label: 'Feed', angle: 128),
    _ItemDef(icon: Icons.send_rounded, label: 'Messages', angle: 156),
    _ItemDef(icon: Icons.smart_display_rounded, label: 'Vidéos', angle: 184),
    _ItemDef(icon: Icons.add_box_outlined, label: 'Nouveau post', angle: 212),
    _ItemDef(isProfile: true, label: 'Profil', angle: 240),
  ];

  static const double _btnSize = 56;
  static const double _itemSize = 52;
  static const double _btnRight = 20;
  static const double _radius = 115.0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _expandAnim = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutBack,
    );
    _fadeAnim = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.7, curve: Curves.easeOut),
    );
    _overlayAnim = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _scaleBtn = Tween<double>(
      begin: 1.0,
      end: 0.75,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
    _rotateBtn = Tween<double>(
      begin: 0.0,
      end: math.pi / 4,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  void toggle() {
    HapticFeedback.mediumImpact();
    setState(() => _isOpen = !_isOpen);
    _isOpen ? _controller.forward() : _controller.reverse();
  }

  void close() {
    if (_isOpen) {
      setState(() => _isOpen = false);
      _controller.reverse();
    }
  }

  void _onItemTap(int index) {
    close();
    Future.delayed(const Duration(milliseconds: 180), () {
      switch (index) {
        case 0:
          widget.onCamera();
          break;
        case 1:
          widget.onFeed();
          break;
        case 2:
          widget.onConversations();
          break;
        case 3:
          widget.onVideos();
          break;
        case 4:
          widget.onNewPost();
          break;
        case 5:
          widget.onProfile();
          break;
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    // Bouton à 3/5 depuis le haut (= 2/5 depuis le bas) + décalé vers le bas (+70)
    final btnTop = size.height * 3 / 5 - _btnSize / 2 + 70;
    final btnRight = _btnRight;

    // Centre absolu du bouton
    final btnCenterX = size.width - btnRight - _btnSize / 2;
    final btnCenterY = btnTop + _btnSize / 2;

    return Stack(
      children: [
        // ── Overlay blur ──────────────────────────────────
        AnimatedBuilder(
          animation: _overlayAnim,
          builder: (_, __) {
            if (_overlayAnim.value == 0) return const SizedBox.shrink();
            return Positioned.fill(
              child: GestureDetector(
                onTap: close,
                child: BackdropFilter(
                  filter: ImageFilter.blur(
                    sigmaX: 10 * _overlayAnim.value,
                    sigmaY: 10 * _overlayAnim.value,
                  ),
                  child: Container(
                    color: Colors.black.withOpacity(0.5 * _overlayAnim.value),
                  ),
                ),
              ),
            );
          },
        ),

        // ── Items radiaux ─────────────────────────────────
        AnimatedBuilder(
          animation: _expandAnim,
          builder: (_, __) {
            return Stack(
              children: _defs.asMap().entries.map((entry) {
                final i = entry.key;
                final def = entry.value;
                final rad = def.angle * math.pi / 180;
                final r = _radius * _expandAnim.value;

                // cos pour X (droite+), sin pour Y (bas+) en coords Flutter
                final offsetX = math.cos(rad) * r;
                final offsetY = math.sin(rad) * r;

                final left = btnCenterX - _itemSize / 2 + offsetX;
                final top = btnCenterY - _itemSize / 2 - offsetY;

                return Positioned(
                  left: left,
                  top: top,
                  child: Opacity(
                    opacity: _fadeAnim.value.clamp(0.0, 1.0),
                    child: GestureDetector(
                      onTap: () => _onItemTap(i),
                      child: _buildItem(def),
                    ),
                  ),
                );
              }).toList(),
            );
          },
        ),

        // ── Bouton + principal ────────────────────────────
        Positioned(
          right: btnRight,
          top: btnTop,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (_, __) => GestureDetector(
              onTap: toggle,
              child: Transform.scale(
                scale: _scaleBtn.value,
                child: Transform.rotate(
                  angle: _rotateBtn.value,
                  child: Container(
                    width: _btnSize,
                    height: _btnSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [
                          Color.fromARGB(255, 0, 0, 2),
                          Color.fromARGB(255, 107, 151, 227),
                          Color.fromARGB(255, 0, 0, 2),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color.fromARGB(
                            255,
                            107,
                            151,
                            227,
                          ).withOpacity(0.45 - 0.2 * _controller.value),
                          blurRadius: 20,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.grid_view_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildItem(_ItemDef def) {
    return ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          width: _itemSize,
          height: _itemSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.fromARGB(255, 0, 0, 2),
                Color.fromARGB(255, 123, 122, 122),
              ],
            ),
            border: Border.all(color: Colors.white.withOpacity(0.22), width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.35),
                blurRadius: 16,
                spreadRadius: 1,
              ),
            ],
          ),
          child: def.isProfile
              ? ClipOval(
                  child: widget.userPhotoUrl != null
                      ? Image.network(
                          widget.userPhotoUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.person_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        )
                      : const Icon(
                          Icons.person_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                )
              : Icon(def.icon, color: Colors.white.withOpacity(0.95), size: 22),
        ),
      ),
    );
  }
}

class _ItemDef {
  final IconData? icon;
  final String label;
  final double angle;
  final bool isProfile;
  const _ItemDef({
    this.icon,
    required this.label,
    required this.angle,
    this.isProfile = false,
  });
}


