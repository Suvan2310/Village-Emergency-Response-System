import 'dart:convert';
import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/database/db_helper.dart';
import '../../core/services/tts_service.dart';
import '../../core/services/localization_service.dart';
import '../../core/widgets/pulsing_warning_card.dart';
import '../../core/widgets/visual_step_guidance.dart';

class FirstAidDetailScreen extends StatefulWidget {
  final String guideId;
  final Map<String, dynamic>? initialGuide;

  const FirstAidDetailScreen({
    super.key,
    required this.guideId,
    this.initialGuide,
  });

  @override
  State<FirstAidDetailScreen> createState() => _FirstAidDetailScreenState();
}

class _FirstAidDetailScreenState extends State<FirstAidDetailScreen>
    with TickerProviderStateMixin {
  Map<String, dynamic>? _guide;
  bool _isLoading = true;
  bool _isPlaying = false;
  int _currentStepIndex = 0;
  bool _isStepByStepMode = true;
  final Set<int> _completedChecklistSteps = {};

  late PageController _pageController;
  late AnimationController _audioWaveController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();

    // Audio visualizer animation controller
    _audioWaveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    // Synchronously pre-populate and cache emergency guide data model
    // Eliminates blank details page bug without requiring manual search fallback
    _guide = widget.initialGuide ??
        DBHelper.instance.getMemoryGuide(widget.guideId) ??
        LocalizationController.instance.getGuide(widget.guideId);
    if (_guide != null && _guide!.isNotEmpty) {
      _isLoading = false;
    }

    _loadDetail();

    // Listen to TTS state & Global Localization updates
    TTSService.instance.addListener(_ttsListener);
    LocalizationController.instance.addListener(_localeListener);
  }

  void _ttsListener() {
    if (mounted) {
      setState(() {
        _isPlaying = TTSService.instance.isPlaying;
        if (_isPlaying) {
          _audioWaveController.repeat(reverse: true);
        } else {
          _audioWaveController.stop();
          _audioWaveController.reset();
        }
      });
    }
  }

  void _localeListener() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    LocalizationController.instance.removeListener(_localeListener);
    TTSService.instance.removeListener(_ttsListener);
    TTSService.instance.stop();
    _pageController.dispose();
    _audioWaveController.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    if (_guide != null && _guide!.isNotEmpty && widget.initialGuide != null) {
      return;
    }
    try {
      final data = await DBHelper.instance.getFirstAidGuide(widget.guideId);
      if (mounted) {
        setState(() {
          _guide = data ?? _guide ?? LocalizationController.instance.getGuide(widget.guideId);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _guide ??= LocalizationController.instance.getGuide(widget.guideId);
          _isLoading = false;
        });
      }
    }
  }

  void _toggleSpeak(String voiceText, String currentLang) async {
    if (_isPlaying) {
      await TTSService.instance.stop();
    } else {
      final speechText = voiceText.isNotEmpty
          ? voiceText
          : (_guide?['voiceGuidanceText'] ?? '');

      await TTSService.instance.setLanguage(currentLang);
      await TTSService.instance.speak(speechText);
    }
  }

  void _speakStep(String stepText, int index, String currentLang) async {
    await TTSService.instance.stop();
    await TTSService.instance.setLanguage(currentLang);
    final speech = LocalizationController.instance
        .formatStepSpeech(index + 1, stepText, currentLang);
    await TTSService.instance.speak(speech);
  }

  void _goToStep(int index, int totalSteps) {
    if (index >= 0 && index < totalSteps) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final loc = LocalizationController.instance;
    final currentLang = loc.currentLanguage;

    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    // Resolve localized content from LocalizationController
    final localizedData = loc.getGuide(widget.guideId, currentLang);

    final defaultCategory = _guide?['category']?.toString() ?? 'First Aid';
    final defaultWarning = _guide?['warningText']?.toString() ?? '';
    final defaultVoiceText = _guide?['voiceGuidanceText']?.toString() ?? '';

    List<dynamic> defaultSteps = [];
    List<dynamic> defaultDos = [];
    List<dynamic> defaultDonts = [];

    if (_guide != null) {
      try {
        if (_guide!['steps'] is List) {
          defaultSteps = _guide!['steps'] as List<dynamic>;
        } else if (_guide!['steps'] is String) {
          defaultSteps = jsonDecode(_guide!['steps']) as List<dynamic>;
        }
      } catch (_) {}

      try {
        if (_guide!['dos'] is List) {
          defaultDos = _guide!['dos'] as List<dynamic>;
        } else if (_guide!['dos'] is String) {
          defaultDos = jsonDecode(_guide!['dos']) as List<dynamic>;
        }
      } catch (_) {}

      try {
        if (_guide!['donts'] is List) {
          defaultDonts = _guide!['donts'] as List<dynamic>;
        } else if (_guide!['donts'] is String) {
          defaultDonts = jsonDecode(_guide!['donts']) as List<dynamic>;
        }
      } catch (_) {}
    }

    final category = localizedData['category']?.toString() ?? defaultCategory;
    final warningText = localizedData['warningText']?.toString() ?? defaultWarning;
    final voiceGuidanceText = localizedData['voiceGuidanceText']?.toString() ?? defaultVoiceText;
    final steps = (localizedData['steps'] as List<dynamic>?) ?? defaultSteps;
    final dos = (localizedData['dos'] as List<dynamic>?) ?? defaultDos;
    final donts = (localizedData['donts'] as List<dynamic>?) ?? defaultDonts;

    return Theme(
      data: theme.copyWith(splashFactory: InkRipple.splashFactory),
      child: Scaffold(
      appBar: AppBar(
        title: Text(
          category,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppTheme.primaryBlue,
        foregroundColor: Colors.white,
        elevation: 1,
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Voice Guidance Control Panel & Language Selection
            _buildVoiceGuidancePanel(
              isDark: isDark,
              loc: loc,
              currentLang: currentLang,
              voiceGuidanceText: voiceGuidanceText,
            ),
            const SizedBox(height: 16),

            // Pulsing High-Priority Critical Safety Warning Box
            PulsingWarningCard(
              warningText: warningText,
              title: loc.tr('critical_safety_alert'),
              icon: Icons.warning_amber_rounded,
            ),
            const SizedBox(height: 20),

            // Step-by-Step Instructions Header & Mode Switcher with responsive wrap
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 8,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      loc.tr('emergency_actions'),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${steps.length} ${loc.tr('key_treatment_steps')}',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.white60 : Colors.black54,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                // Mode Toggle Button (Slider vs List)
                Container(
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF2C2C2C) : Colors.grey[200],
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: _buildModeButton(
                          icon: Icons.view_carousel_rounded,
                          label: loc.tr('step_slider'),
                          isSelected: _isStepByStepMode,
                          onTap: () {
                            setState(() {
                              _isStepByStepMode = true;
                            });
                          },
                        ),
                      ),
                      Flexible(
                        child: _buildModeButton(
                          icon: Icons.format_list_bulleted_rounded,
                          label: loc.tr('checklist'),
                          isSelected: !_isStepByStepMode,
                          onTap: () {
                            setState(() {
                              _isStepByStepMode = false;
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Animated Switcher between Step Slider and Checklist
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 250),
              crossFadeState: _isStepByStepMode
                  ? CrossFadeState.showFirst
                  : CrossFadeState.showSecond,
              firstChild: _buildStepSlider(steps, isDark, loc, currentLang),
              secondChild: _buildChecklistView(steps, theme, isDark, currentLang),
            ),
            const SizedBox(height: 24),

            // Dos & Don'ts Section
            _buildDosAndDontsSection(dos, donts, isDark, theme, loc),
            const SizedBox(height: 16),
          ],
        ),
      ),
    ),
  );
  }

  Widget _buildModeButton({
    required IconData icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primaryBlue : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? Colors.white : Colors.grey[600],
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? Colors.white : Colors.grey[600],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Voice Guidance Control Panel with Audio Wave Cues & Language Dropdown
  Widget _buildVoiceGuidancePanel({
    required bool isDark,
    required LocalizationController loc,
    required String currentLang,
    required String voiceGuidanceText,
  }) {
    final isBtnPlaying = _isPlaying;
    final btnLabel = isBtnPlaying
        ? loc.tr('stop_voice_guidance')
        : '${loc.tr('start_voice_guidance')} (${currentLang.toUpperCase()})';

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isBtnPlaying
              ? AppTheme.primaryBlue.withOpacity(0.5)
              : Colors.transparent,
          width: 1.5,
        ),
      ),
      color: isDark
          ? const Color(0xFF1E2638)
          : AppTheme.primaryBlue.withOpacity(0.06),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryBlue.withOpacity(0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.record_voice_over_rounded,
                        color: AppTheme.primaryBlue,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        loc.tr('voice_guidance'),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    if (isBtnPlaying) ...[
                      const SizedBox(width: 6),
                      _buildAudioVisualizer(),
                    ],
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF2A2A2A) : Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.withOpacity(0.3)),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: loc.supportedLanguages.contains(currentLang)
                          ? currentLang
                          : 'english',
                      isDense: true,
                      items: loc.supportedLanguages.map((lang) {
                        return DropdownMenuItem(
                          value: lang,
                          child: Text(
                            lang.toUpperCase(),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) async {
                        if (val != null) {
                          await loc.setLanguage(val);
                          if (_isPlaying) {
                            _toggleSpeak(voiceGuidanceText, val);
                            _toggleSpeak(voiceGuidanceText, val);
                          }
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      isBtnPlaying ? AppTheme.emergencyRed : AppTheme.primaryBlue,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: isBtnPlaying ? 3 : 1,
                ),
                onPressed: () => _toggleSpeak(voiceGuidanceText, currentLang),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      isBtnPlaying
                          ? Icons.stop_circle_outlined
                          : Icons.play_circle_filled_rounded,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        btnLabel,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Audio wave visualizer animation
  Widget _buildAudioVisualizer() {
    return AnimatedBuilder(
      animation: _audioWaveController,
      builder: (context, child) {
        final val = _audioWaveController.value;
        return Row(
          children: [
            _waveBar(6 + (val * 10)),
            const SizedBox(width: 2),
            _waveBar(16 - (val * 8)),
            const SizedBox(width: 2),
            _waveBar(8 + (val * 8)),
          ],
        );
      },
    );
  }

  Widget _waveBar(double height) {
    return Container(
      width: 3,
      height: height.clamp(4.0, 16.0),
      decoration: BoxDecoration(
        color: AppTheme.primaryBlue,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }

  // Interactive Step Slider with PageView and Animated Indicators
  Widget _buildStepSlider(
    List<dynamic> steps,
    bool isDark,
    LocalizationController loc,
    String currentLang,
  ) {
    final totalSteps = steps.isNotEmpty ? steps.length : 1;
    final progress = (_currentStepIndex + 1) / totalSteps;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF333333) : Colors.grey.shade200,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Step Header & Progress Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Column(
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryBlue.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        loc.formatStepHeader(_currentStepIndex + 1, totalSteps, currentLang),
                        style: const TextStyle(
                          color: AppTheme.primaryBlue,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    // Step Dots Indicator
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(totalSteps, (index) {
                        final isCurrent = index == _currentStepIndex;
                        final isCompleted = index < _currentStepIndex;
                        return GestureDetector(
                          onTap: () => _goToStep(index, totalSteps),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOut,
                            margin: const EdgeInsets.symmetric(horizontal: 2.0),
                            width: isCurrent ? 14 : 5,
                            height: 5,
                            decoration: BoxDecoration(
                              color: isCurrent
                                  ? AppTheme.primaryBlue
                                  : (isCompleted
                                      ? AppTheme.primaryGreen
                                      : Colors.grey.withOpacity(0.3)),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Smooth Animated Progress Bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: TweenAnimationBuilder<double>(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeInOut,
                    tween: Tween<double>(begin: 0, end: progress),
                    builder: (context, value, child) {
                      return LinearProgressIndicator(
                        value: value,
                        backgroundColor: isDark
                            ? const Color(0xFF2E2E2E)
                            : Colors.grey.shade100,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                            AppTheme.primaryBlue),
                        minHeight: 4,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          // Dynamic Visual Animation Engine for Active Step
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: VisualStepGuidance(
              guideId: widget.guideId,
              stepIndex: _currentStepIndex,
              height: 145,
            ),
          ),
          const Divider(height: 1),

          // PageView Step Carousel with clean centered typography & compact layout
          SizedBox(
            height: 165,
            child: PageView.builder(
              controller: _pageController,
              physics: const BouncingScrollPhysics(),
              itemCount: totalSteps,
              onPageChanged: (index) {
                setState(() {
                  _currentStepIndex = index;
                });
              },
              itemBuilder: (context, index) {
                final stepText = steps.isNotEmpty ? steps[index].toString() : '';
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 10.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Centered Step Badge
                      Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [AppTheme.primaryBlue, Color(0xFF0043CE)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x330F62FE),
                              blurRadius: 5,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            '${index + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Centered Step Description Text
                      Expanded(
                        child: Center(
                          child: SingleChildScrollView(
                            physics: const BouncingScrollPhysics(),
                            child: Text(
                              stepText,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white : Colors.black87,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      // Centered Read Step aloud button
                      Center(
                        child: TextButton.icon(
                          onPressed: () => _speakStep(stepText, index, currentLang),
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.primaryBlue,
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          ),
                          icon: const Icon(Icons.volume_up_outlined, size: 16),
                          label: Text(
                            loc.tr('read_step'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const Divider(height: 1),

          // Step Slider Navigation Controls (Previous & Next) with responsive flex
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 10.0),
            child: Row(
              children: [
                // Previous Button
                Expanded(
                  child: OutlinedButton(
                    onPressed: _currentStepIndex > 0
                        ? () => _goToStep(_currentStepIndex - 1, totalSteps)
                        : null,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      side: BorderSide(
                        color: _currentStepIndex > 0
                            ? AppTheme.primaryBlue
                            : Colors.grey.withOpacity(0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.arrow_back_rounded, size: 16),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            loc.tr('previous'),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // Next or Finish Button
                Expanded(
                  child: ElevatedButton(
                    onPressed: _currentStepIndex < totalSteps - 1
                        ? () => _goToStep(_currentStepIndex + 1, totalSteps)
                        : () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(loc.tr('all_steps_reviewed')),
                                backgroundColor: AppTheme.primaryGreen,
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _currentStepIndex == totalSteps - 1
                          ? AppTheme.primaryGreen
                          : AppTheme.primaryBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      elevation: 1,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _currentStepIndex == totalSteps - 1
                              ? Icons.check_circle_outline
                              : Icons.arrow_forward_rounded,
                          size: 16,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            _currentStepIndex == totalSteps - 1
                                ? loc.tr('all_steps_done')
                                : loc.tr('next_step'),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                            style: const TextStyle(
                                fontSize: 12.5, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Sleek, High-Contrast Compact Checklist View
  Widget _buildChecklistView(
    List<dynamic> steps,
    ThemeData theme,
    bool isDark,
    String currentLang,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF333333) : Colors.grey.shade200,
        ),
      ),
      padding: const EdgeInsets.all(12),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: steps.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final stepText = steps[index].toString();
          final isCompleted = _completedChecklistSteps.contains(index);

          return Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                setState(() {
                  if (_completedChecklistSteps.contains(index)) {
                    _completedChecklistSteps.remove(index);
                  } else {
                    _completedChecklistSteps.add(index);
                  }
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: isCompleted
                      ? (isDark ? const Color(0xFF0F291E) : const Color(0xFFE8F5E9))
                      : (isDark ? const Color(0xFF141923) : const Color(0xFFF8FAFD)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isCompleted
                        ? AppTheme.primaryGreen.withOpacity(0.7)
                        : (isDark ? const Color(0xFF2D3748) : const Color(0xFFE2E8F0)),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: isCompleted
                          ? AppTheme.primaryGreen
                          : AppTheme.primaryBlue,
                      child: isCompleted
                          ? const Icon(Icons.check, size: 16, color: Colors.white)
                          : Text(
                              '${index + 1}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        stepText,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: isCompleted
                              ? (isDark ? Colors.white60 : Colors.black45)
                              : (isDark ? Colors.white : Colors.black87),
                          decoration: isCompleted
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.volume_up, size: 18),
                      color: AppTheme.primaryBlue,
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _speakStep(stepText, index, currentLang),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // Dos & Don'ts Section
  Widget _buildDosAndDontsSection(
    List<dynamic> dos,
    List<dynamic> donts,
    bool isDark,
    ThemeData theme,
    LocalizationController loc,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // DOs Card
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF112818) : const Color(0xFFEBF9F1),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppTheme.primaryGreen.withOpacity(0.4),
                width: 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      color: AppTheme.primaryGreen,
                      size: 18,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        loc.tr('dos'),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: AppTheme.primaryGreen,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...dos.map(
                  (item) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '✓ ',
                          style: TextStyle(
                            color: AppTheme.primaryGreen,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '$item',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),

        // DONTs Card
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF2E1517) : const Color(0xFFFFF0F0),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppTheme.emergencyRed.withOpacity(0.4),
                width: 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.cancel_rounded,
                      color: AppTheme.emergencyRed,
                      size: 18,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        loc.tr('donts'),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: AppTheme.emergencyRed,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...donts.map(
                  (item) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '✕ ',
                          style: TextStyle(
                            color: AppTheme.emergencyRed,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '$item',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.35,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
