import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:ui';
import 'dart:math' as math;

/// Barre de navigation avec bulle indicatrice draggable
/// L'utilisateur peut glisser la bulle pour naviguer entre les pages
class DraggableNavBar extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int> onIndexChanged;
  final List<NavItem> items;
  final String? userPhotoUrl;
  final VoidCallback? onPostTap;
  final VoidCallback? onLiveTap;
  final VoidCallback? onStoryTap;

  const DraggableNavBar({
    super.key,
    required this.currentIndex,
    required this.onIndexChanged,
    required this.items,
    this.userPhotoUrl,
    this.onPostTap,
    this.onLiveTap,
    this.onStoryTap,
  });

  @override
  State<DraggableNavBar> createState() => _DraggableNavBarState();
}

class NavItem {
  final IconData? icon;
  final Widget? customIcon;
  final String label;
  final VoidCallback? onTap;

  const NavItem({this.icon, this.customIcon, required this.label, this.onTap})
    : assert(
        icon != null || customIcon != null,
        'NavItem doit avoir soit icon soit customIcon',
      );
}

class _DraggableNavBarState extends State<DraggableNavBar>
    with TickerProviderStateMixin {
  late AnimationController _bubbleCtrl;
  late AnimationController _bounceCtrl;
  late AnimationController _shimmerCtrl;

  // Drag state
  double _dragX = 0.0;
  bool _isDragging = false;
  double _barWidth = 0.0;
  int _dragTargetIndex = 0;

  // Menu state
  bool _showMenu = false;
  late AnimationController _menuCtrl;
  late Animation<double> _menuAnim;

  // Constantes
  static const double _pillRadius = 100.0;
  static const double _barHeight = 68.0;
  static const double _bubbleVPad = 7.0;

  @override
  void initState() {
    super.initState();
    _bubbleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
    );
    _bounceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    _shimmerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();
    _menuCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _menuAnim = CurvedAnimation(parent: _menuCtrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _bubbleCtrl.dispose();
    _bounceCtrl.dispose();
    _shimmerCtrl.dispose();
    _menuCtrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(DraggableNavBar old) {
    super.didUpdateWidget(old);
    if (old.currentIndex != widget.currentIndex && !_isDragging) {
      _bubbleCtrl.forward(from: 0);
      _bounceCtrl.forward(from: 0).then((_) => _bounceCtrl.reverse());
    }
  }

  int _getIndexFromPosition(double x, double width) {
    final itemWidth = width / widget.items.length;
    final index = (x / itemWidth).floor().clamp(0, widget.items.length - 1);
    return index;
  }

  void _onDragStart(DragStartDetails details) {
    setState(() {
      _isDragging = true;
      _dragX = details.localPosition.dx;
    });
  }

  void _onDragUpdate(DragUpdateDetails details) {
    setState(() {
      _dragX += details.delta.dx;
      _dragX = _dragX.clamp(0.0, _barWidth);
      _dragTargetIndex = _getIndexFromPosition(_dragX, _barWidth);
    });
  }

  void _onDragEnd(DragEndDetails details) {
    final targetIndex = _getIndexFromPosition(_dragX, _barWidth);
    setState(() {
      _isDragging = false;
      _dragX = 0;
    });

    if (targetIndex != widget.currentIndex) {
      HapticFeedback.lightImpact();
      widget.onIndexChanged(targetIndex);
    }
  }

  void _onTap(int index) {
    print('DEBUG: _onTap called with index: $index');
    // Bouton + (index 2) : afficher/masquer le menu
    if (index == 2) {
      print('DEBUG: Bouton + detected, toggling menu');
      HapticFeedback.lightImpact();
      setState(() {
        _showMenu = !_showMenu;
        print('DEBUG: _showMenu = $_showMenu');
        if (_showMenu) {
          _menuCtrl.forward();
        } else {
          _menuCtrl.reverse();
        }
      });
      return;
    }

    // Autres boutons : navigation normale
    if (index == widget.currentIndex) return;
    HapticFeedback.lightImpact();
    widget.onIndexChanged(index);
    widget.items[index].onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).padding.bottom;

    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: SizedBox(
        height: _barHeight + bottomPad + 12 + (_showMenu ? 70 : 0),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.only(
              bottom: bottomPad > 0 ? bottomPad - 4 : 10,
            ),
            child: FractionallySizedBox(
              widthFactor: 0.70,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  _barWidth = constraints.maxWidth;

                  return Stack(
                    children: [
                      // Menu contextuel (au-dessus du navbar)
                      if (_showMenu)
                        Positioned(
                          bottom: _barHeight + 8,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: _MenuWidget(
                              animation: _menuAnim,
                              onPostTap: () {
                                widget.onPostTap?.call();
                                setState(() {
                                  _showMenu = false;
                                  _menuCtrl.reverse();
                                });
                              },
                              onLiveTap: () {
                                widget.onLiveTap?.call();
                                setState(() {
                                  _showMenu = false;
                                  _menuCtrl.reverse();
                                });
                              },
                              onStoryTap: () {
                                widget.onStoryTap?.call();
                                setState(() {
                                  _showMenu = false;
                                  _menuCtrl.reverse();
                                });
                              },
                            ),
                          ),
                        ),
                      // Navbar principal
                      GestureDetector(
                        onHorizontalDragStart: _onDragStart,
                        onHorizontalDragUpdate: _onDragUpdate,
                        onHorizontalDragEnd: _onDragEnd,
                        child: AnimatedBuilder(
                          animation: Listenable.merge([
                            _bubbleCtrl,
                            _bounceCtrl,
                            _shimmerCtrl,
                          ]),
                          builder: (context, _) {
                            return _GlassBarShell(
                              pillRadius: _pillRadius,
                              shimmerProgress: _shimmerCtrl.value,
                              child: SizedBox(
                                height: _barHeight,
                                child: Stack(
                                  children: [
                                    // Bulle indicatrice draggable
                                    _DraggableBubbleIndicator(
                                      currentIndex: widget.currentIndex,
                                      dragX: _isDragging ? _dragX : null,
                                      dragTargetIndex: _dragTargetIndex,
                                      isDragging: _isDragging,
                                      itemCount: widget.items.length,
                                      bounceProgress: _bounceCtrl.value,
                                      barHeight: _barHeight,
                                      vPad: _bubbleVPad,
                                      pillRadius: _pillRadius,
                                      barWidth: _barWidth,
                                      animationProgress: _bubbleCtrl.value,
                                    ),
                                    // Icônes cliquables
                                    Row(
                                      children: widget.items
                                          .asMap()
                                          .entries
                                          .map((entry) {
                                            final index = entry.key;
                                            final item = entry.value;
                                            final isActive =
                                                widget.currentIndex == index;
                                            return Expanded(
                                              child: GestureDetector(
                                                onTap: () => _onTap(index),
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                child: _NavIconWidget(
                                                  icon: item.icon,
                                                  customIcon: item.customIcon,
                                                  isActive: isActive,
                                                  bounceProgress: isActive
                                                      ? _bounceCtrl.value
                                                      : 0.0,
                                                  photoUrl:
                                                      index ==
                                                          widget.items.length -
                                                              1
                                                      ? widget.userPhotoUrl
                                                      : null,
                                                ),
                                              ),
                                            );
                                          })
                                          .toList(),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════
// BULLE INDICATRICE DRAGGABLE
// ═════════════════════════════════════════════════════════════
class _DraggableBubbleIndicator extends StatelessWidget {
  final int currentIndex;
  final double? dragX;
  final int dragTargetIndex;
  final bool isDragging;
  final int itemCount;
  final double bounceProgress;
  final double barHeight;
  final double vPad;
  final double pillRadius;
  final double barWidth;
  final double animationProgress;

  const _DraggableBubbleIndicator({
    required this.currentIndex,
    required this.dragX,
    required this.dragTargetIndex,
    required this.isDragging,
    required this.itemCount,
    required this.bounceProgress,
    required this.barHeight,
    required this.vPad,
    required this.pillRadius,
    required this.barWidth,
    required this.animationProgress,
  });

  @override
  Widget build(BuildContext context) {
    final itemW = barWidth / itemCount;
    final bubbleW = itemW - 10.0;
    final bubbleH = barHeight - vPad * 2;

    // Position X
    double currentX;
    if (isDragging && dragX != null) {
      // Pendant le drag, la bulle suit le doigt
      currentX = dragX!.clamp(bubbleW / 2, barWidth - bubbleW / 2);
    } else {
      // Position normale centrée sur l'item actif
      currentX = (currentIndex + 0.5) * itemW;
    }

    // Animation bounce
    final bounceScale = 1.0 + 0.07 * math.sin(bounceProgress * math.pi);

    // Effet de squish pendant le drag
    final scaleX = isDragging ? 1.15 : 1.0 * bounceScale;
    final scaleY = isDragging ? 0.92 : 1.0;

    return CustomPaint(
      painter: _BubblePainter(
        x: currentX,
        y: barHeight / 2,
        w: bubbleW,
        h: bubbleH,
        scaleX: scaleX,
        scaleY: scaleY,
        pillRadius: pillRadius,
        isDragging: isDragging,
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════
// GLASS BAR SHELL
// ═════════════════════════════════════════════════════════════
class _GlassBarShell extends StatelessWidget {
  final Widget child;
  final double shimmerProgress;
  final double pillRadius;

  const _GlassBarShell({
    required this.child,
    required this.shimmerProgress,
    required this.pillRadius,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(pillRadius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: CustomPaint(
          painter: _GlassBarPainter(
            shimmerProgress: shimmerProgress,
            pillRadius: pillRadius,
          ),
          child: child,
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════
// PAINTER — Barre de navigation
// ═════════════════════════════════════════════════════════════
class _GlassBarPainter extends CustomPainter {
  final double shimmerProgress;
  final double pillRadius;

  const _GlassBarPainter({
    required this.shimmerProgress,
    required this.pillRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(pillRadius);
    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height),
      r,
    );

    // 1. Fond semi-transparent
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color.fromARGB(255, 244, 244, 247).withOpacity(0.09),
            const Color.fromARGB(255, 247, 247, 253).withOpacity(0.09),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    // 2. Overlay vitre
    canvas.drawRRect(rrect, Paint()..color = Colors.white.withOpacity(0.055));

    // 3. Reflet lumineux horizontal
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, size.width, 1.5), r),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Colors.white.withOpacity(0.0),
            Colors.white.withOpacity(0.22),
            Colors.white.withOpacity(0.38),
            Colors.white.withOpacity(0.22),
            Colors.white.withOpacity(0.0),
          ],
          stops: const [0.0, 0.25, 0.5, 0.75, 1.0],
        ).createShader(Rect.fromLTWH(0, 0, size.width, 2)),
    );

    // 4. Bordure
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0.55, 0.55, size.width - 1.1, size.height - 1.1),
        Radius.circular(pillRadius - 0.5),
      ),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withOpacity(0.65),
            Colors.white.withOpacity(0.30),
            Colors.white.withOpacity(0.08),
            Colors.white.withOpacity(0.04),
          ],
          stops: const [0.0, 0.3, 0.7, 1.0],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );

    // 5. Shimmer animé
    final shimmerX = -size.width * 0.4 + size.width * 1.8 * shimmerProgress;
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader =
            LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                Colors.white.withOpacity(0.0),
                Colors.white.withOpacity(0.06),
                Colors.white.withOpacity(0.0),
              ],
            ).createShader(
              Rect.fromLTWH(shimmerX, 0, size.width * 0.4, size.height),
            ),
    );
  }

  @override
  bool shouldRepaint(_GlassBarPainter old) =>
      old.shimmerProgress != shimmerProgress;
}

// ═════════════════════════════════════════════════════════════
// PAINTER — Bulle indicatrice
// ═════════════════════════════════════════════════════════════
class _BubblePainter extends CustomPainter {
  final double x;
  final double y;
  final double w;
  final double h;
  final double scaleX;
  final double scaleY;
  final double pillRadius;
  final bool isDragging;

  const _BubblePainter({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    required this.scaleX,
    required this.scaleY,
    required this.pillRadius,
    required this.isDragging,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(x, y);
    canvas.scale(scaleX, scaleY);

    final rect = Rect.fromCenter(center: Offset.zero, width: w, height: h);
    final r = Radius.circular(pillRadius);
    final rrect = RRect.fromRectAndRadius(rect, r);

    // Glow externe
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: w + 8, height: h + 8),
        Radius.circular(pillRadius + 4),
      ),
      Paint()
        ..color = Colors.white.withOpacity(isDragging ? 0.12 : 0.05)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );

    // Corps principal
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color.fromARGB(255, 210, 218, 240).withOpacity(0.35),
            const Color.fromARGB(255, 190, 202, 232).withOpacity(0.48),
          ],
        ).createShader(rect),
    );

    // Overlay vitre
    canvas.drawRRect(rrect, Paint()..color = Colors.white.withOpacity(0.12));

    // Reflet spéculaire
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.65, -0.75),
          radius: 0.85,
          colors: [
            Colors.white.withOpacity(0.32),
            Colors.white.withOpacity(0.0),
          ],
        ).createShader(rect),
    );

    // Bordure
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: w - 1.0, height: h - 1.0),
        Radius.circular(pillRadius - 0.5),
      ),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withOpacity(0.75),
            Colors.white.withOpacity(0.32),
            Colors.white.withOpacity(0.08),
            Colors.white.withOpacity(0.0),
          ],
          stops: const [0.0, 0.35, 0.70, 1.0],
        ).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(_BubblePainter old) =>
      old.x != x ||
      old.y != y ||
      old.w != w ||
      old.h != h ||
      old.scaleX != scaleX ||
      old.scaleY != scaleY;
}

// ═════════════════════════════════════════════════════════════
// WIDGET — Menu contextuel (Post, Live, Story)
// ═════════════════════════════════════════════════════════════
class _MenuWidget extends StatelessWidget {
  final Animation<double> animation;
  final VoidCallback onPostTap;
  final VoidCallback onLiveTap;
  final VoidCallback onStoryTap;

  const _MenuWidget({
    required this.animation,
    required this.onPostTap,
    required this.onLiveTap,
    required this.onStoryTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final opacity = animation.value;
        final yOffset = (1 - animation.value) * 20;

        return Opacity(
          opacity: opacity,
          child: Transform.translate(
            offset: Offset(0, yOffset),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.75),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.white.withOpacity(0.15),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _MenuButton(
                    icon: Icons.edit_rounded,
                    label: 'Post',
                    onTap: onPostTap,
                  ),
                  const SizedBox(width: 8),
                  _MenuButton(
                    icon: Icons.videocam_rounded,
                    label: 'Live',
                    onTap: onLiveTap,
                  ),
                  const SizedBox(width: 8),
                  _MenuButton(
                    icon: Icons.camera_alt_rounded,
                    label: 'Story',
                    onTap: onStoryTap,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MenuButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MenuButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 18),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════
// WIDGET — Icône de navigation
// ═════════════════════════════════════════════════════════════
class _NavIconWidget extends StatelessWidget {
  final IconData? icon;
  final Widget? customIcon;
  final bool isActive;
  final double bounceProgress;
  final String? photoUrl;

  const _NavIconWidget({
    this.icon,
    this.customIcon,
    required this.isActive,
    required this.bounceProgress,
    this.photoUrl,
  });

  @override
  Widget build(BuildContext context) {
    final bounceScale = 1.0 + 0.15 * math.sin(bounceProgress * math.pi);

    return Transform.scale(
      scale: bounceScale,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (photoUrl != null)
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isActive
                      ? const Color(0xFF1A3A7A)
                      : Colors.white.withOpacity(0.35),
                  width: isActive ? 2.0 : 1.5,
                ),
              ),
              child: ClipOval(
                child: Image.network(
                  photoUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Icon(
                    Icons.person_rounded,
                    color: isActive
                        ? const Color(0xFF1A3A7A)
                        : Colors.white.withOpacity(0.60),
                    size: 20,
                  ),
                ),
              ),
            )
          else if (customIcon != null)
            ColorFiltered(
              colorFilter: ColorFilter.mode(
                isActive ? const Color(0xFF1A3A7A) : Colors.white,
                BlendMode.srcIn,
              ),
              child: customIcon!,
            )
          else
            Icon(
              icon,
              size: 28,
              color: isActive ? const Color(0xFF1A3A7A) : Colors.white,
            ),
        ],
      ),
    );
  }
}
