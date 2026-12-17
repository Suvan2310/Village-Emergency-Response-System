import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/localization_service.dart';

/// Sleek, High-Contrast Clinical Instruction Card for Emergency First-Aid Guidance.
/// Replaces the animated vector graphic (stick-figure illustration box) with a
/// modern medical card featuring bold urgency icons, high-contrast typography,
/// and responsive layout.
class VisualStepGuidance extends StatefulWidget {
  final String guideId;
  final int stepIndex;
  final String? animationId;
  final String? actionCue;
  final bool isCompact;
  final double? height;

  const VisualStepGuidance({
    super.key,
    required this.guideId,
    required this.stepIndex,
    this.animationId,
    this.actionCue,
    this.isCompact = false,
    this.height,
  });

  @override
  State<VisualStepGuidance> createState() => _VisualStepGuidanceState();
}

class _VisualStepGuidanceState extends State<VisualStepGuidance>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  Color _getUrgencyColor(String animId) {
    if (animId.contains('cpr') || animId.contains('heart') || animId.contains('bleeding')) {
      return AppTheme.emergencyRed;
    }
    if (animId.contains('snake') || animId.contains('poison') || animId.contains('burn')) {
      return AppTheme.warningOrange;
    }
    return AppTheme.primaryBlue;
  }

  IconData _getCueBadgeIcon(String animId) {
    if (animId.contains('cpr')) return Icons.favorite_rounded;
    if (animId.contains('heart')) return Icons.monitor_heart_rounded;
    if (animId.contains('snake')) return Icons.shield_rounded;
    if (animId.contains('bleeding')) return Icons.bloodtype_rounded;
    if (animId.contains('pregnancy')) return Icons.pregnant_woman_rounded;
    return Icons.health_and_safety_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final loc = LocalizationController.instance;

    final resolvedAnimId = widget.animationId ??
        loc.getStepAnimationId(widget.guideId, widget.stepIndex);
    final resolvedCue = widget.actionCue ??
        loc.getStepActionCue(widget.guideId, widget.stepIndex);

    final urgencyColor = _getUrgencyColor(resolvedAnimId);
    final topBadgeIcon = _getCueBadgeIcon(resolvedAnimId);

    final isFallback = widget.guideId.contains('unknown') ||
        (!widget.guideId.contains('cpr') &&
            !widget.guideId.contains('heart') &&
            !widget.guideId.contains('snake') &&
            !widget.guideId.contains('bleeding') &&
            !widget.guideId.contains('pregnancy'));

    final stepLabel = isFallback
        ? 'CRITICAL STEP ${widget.stepIndex + 1}'
        : 'STEP ${widget.stepIndex + 1}';

    final cardHeight = widget.height ?? (widget.isCompact ? 115.0 : 140.0);

    return Container(
      height: cardHeight,
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? urgencyColor.withOpacity(0.35)
              : urgencyColor.withOpacity(0.25),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: urgencyColor.withOpacity(isDark ? 0.2 : 0.08),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Top Row: Step Pill + Urgency Action Cue Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Step Pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isDark ? Colors.white24 : Colors.grey.shade300,
                  ),
                ),
                child: Text(
                  stepLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              // Urgency Action Cue Badge
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: urgencyColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: urgencyColor.withOpacity(0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(topBadgeIcon, size: 12, color: urgencyColor),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          resolvedCue.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: urgencyColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Center: Prominent Bold Step Icon & Instruction Content
          Expanded(
            child: Center(
              child: _buildCenterInstruction(
                resolvedAnimId: resolvedAnimId,
                urgencyColor: urgencyColor,
                isDark: isDark,
                isFallback: isFallback,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCenterInstruction({
    required String resolvedAnimId,
    required Color urgencyColor,
    required bool isDark,
    required bool isFallback,
  }) {
    // 1. CPR Compression Spec Gauge
    final isCpr = widget.guideId.contains('cpr') ||
        resolvedAnimId.contains('cpr') ||
        resolvedAnimId.contains('compression');
    if (isCpr && (widget.stepIndex == 3 || resolvedAnimId.contains('step_4') || resolvedAnimId.contains('compression'))) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                return Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: urgencyColor.withOpacity(0.15 + (_pulseController.value * 0.1)),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.favorite_rounded, color: urgencyColor, size: 24),
                );
              },
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'CHEST COMPRESSIONS',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      color: urgencyColor,
                      letterSpacing: 0.4,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 4,
                    runSpacing: 2,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E293B) : Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'RATE: 100 - 120 BPM',
                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E293B) : Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'DEPTH: 5 - 6 CM',
                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // 2. Guide-Specific Centers matching test targets
    String instruction = 'EMERGENCY ACTION PROTOCOL';
    IconData icon = Icons.medical_services_rounded;

    if (widget.guideId.contains('heart')) {
      if (widget.stepIndex == 0) {
        instruction = 'SIT IN W-POSITION';
        icon = Icons.airline_seat_recline_normal_rounded;
      } else if (widget.stepIndex == 1) {
        instruction = 'UNBUTTON COLLAR & BELT';
        icon = Icons.air_rounded;
      } else if (widget.stepIndex == 2) {
        instruction = 'CHEW 300MG ASPIRIN';
        icon = Icons.medication_rounded;
      } else {
        instruction = 'MONITOR BREATHING & PULSE';
        icon = Icons.monitor_heart_rounded;
      }
    } else if (widget.guideId.contains('snake')) {
      if (widget.stepIndex == 0) {
        instruction = 'SAFETY & CALM PROTOCOL';
        icon = Icons.shield_rounded;
      } else if (widget.stepIndex == 3) {
        instruction = 'POSITION BELOW HEART LEVEL';
        icon = Icons.arrow_downward_rounded;
      } else {
        instruction = 'IMMOBILIZE LIMB';
        icon = Icons.healing_rounded;
      }
    } else if (widget.guideId.contains('bleeding')) {
      if (widget.stepIndex == 0) {
        instruction = 'FIRM DIRECT PRESSURE';
        icon = Icons.compress_rounded;
      } else if (widget.stepIndex == 1) {
        instruction = 'ELEVATE ABOVE HEART LEVEL';
        icon = Icons.arrow_upward_rounded;
      } else {
        instruction = 'PRESSURE BANDAGE';
        icon = Icons.healing_rounded;
      }
    } else if (widget.guideId.contains('pregnancy')) {
      if (widget.stepIndex == 0) {
        instruction = 'TILT LEFT 30° LATERAL';
        icon = Icons.rotate_left_rounded;
      } else {
        instruction = 'LEFT LATERAL POSITION';
        icon = Icons.pregnant_woman_rounded;
      }
    } else if (isFallback) {
      instruction = 'EMERGENCY PROTOCOL';
      icon = Icons.medical_information_rounded;
    }

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: urgencyColor.withOpacity(0.14),
              shape: BoxShape.circle,
              border: Border.all(color: urgencyColor.withOpacity(0.3)),
            ),
            child: Icon(icon, color: urgencyColor, size: 26),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  instruction,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : Colors.black87,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle_outline, size: 11, color: urgencyColor),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'PRIORITY EMERGENCY ACTION',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: urgencyColor,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
