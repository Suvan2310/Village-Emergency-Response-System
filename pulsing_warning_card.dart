import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// A high-priority emergency warning card with a subtle pulsing border glow
/// and icon animation. Rendered with RepaintBoundary and AnimatedBuilder for
/// smooth 60fps performance without blocking the UI thread.
class PulsingWarningCard extends StatefulWidget {
  final String warningText;
  final String title;
  final IconData icon;
  final Widget? child;
  final bool isCompact;
  final VoidCallback? onTap;

  const PulsingWarningCard({
    super.key,
    required this.warningText,
    this.title = 'CRITICAL SAFETY ALERT',
    this.icon = Icons.warning_amber_rounded,
    this.child,
    this.isCompact = false,
    this.onTap,
  });

  @override
  State<PulsingWarningCard> createState() => _PulsingWarningCardState();
}

class _PulsingWarningCardState extends State<PulsingWarningCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _pulseAnimation;
  late Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.15).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine),
    );

    _glowAnimation = Tween<double>(begin: 2.0, end: 8.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final glowRadius = _glowAnimation.value;
          final pulseVal = _controller.value;

          return Container(
            decoration: BoxDecoration(
              color: isDark
                  ? Color.lerp(
                      const Color(0xFF2B1214),
                      const Color(0xFF381619),
                      pulseVal,
                    )
                  : Color.lerp(
                      const Color(0xFFFFF5F5),
                      const Color(0xFFFFECEC),
                      pulseVal,
                    ),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppTheme.emergencyRed.withOpacity(0.6 + (pulseVal * 0.4)),
                width: 1.8 + (pulseVal * 0.6),
              ),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.emergencyRed.withOpacity(0.15 + (pulseVal * 0.25)),
                  blurRadius: glowRadius,
                  spreadRadius: pulseVal * 2.5,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: child,
          );
        },
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: widget.onTap,
            child: Padding(
              padding: EdgeInsets.all(widget.isCompact ? 12.0 : 16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      ScaleTransition(
                        scale: _pulseAnimation,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: AppTheme.emergencyRed.withOpacity(0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            widget.icon,
                            color: AppTheme.emergencyRed,
                            size: widget.isCompact ? 20 : 26,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          widget.title,
                          style: TextStyle(
                            color: isDark ? const Color(0xFFFF6B6B) : AppTheme.emergencyRed,
                            fontWeight: FontWeight.w800,
                            fontSize: widget.isCompact ? 12 : 13,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: widget.isCompact ? 8 : 12),
                  Text(
                    widget.warningText,
                    style: TextStyle(
                      color: isDark ? Colors.white.withOpacity(0.95) : const Color(0xFF1E1E1E),
                      fontWeight: FontWeight.w600,
                      fontSize: widget.isCompact ? 13 : 14.5,
                      height: 1.45,
                    ),
                  ),
                  if (widget.child != null) ...[
                    const SizedBox(height: 12),
                    widget.child!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
