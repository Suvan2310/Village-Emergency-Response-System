import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/services/triage/neuro_semantic_vector_engine.dart';
import '../../core/theme/app_theme.dart';
import '../first_aid/first_aid_detail_screen.dart';

/// Selectable Engine Modes for NeuroSymptom AI
enum TriageEngineMode {
  offlineVector128D, // 128-Dim dense vector space + cosine similarity
}

/// Isolated message model for NeuroSymptom AI Semantic Chat Screen
class SemanticChatMessage {
  final String id;
  String text;
  final bool isUser;
  final DateTime timestamp;
  final SemanticMatchResult? semanticResult;

  SemanticChatMessage({
    required this.id,
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.semanticResult,
  });
}

/// Standalone, isolated screen for NeuroSymptom AI:
/// Powered by Local Semantic Embedding & Vector Similarity Triage Engine (128-Dim).
/// Operates 100% offline with zero cloud dependency and zero telemetry.
class SemanticChatScreen extends StatefulWidget {
  final TriageEngineMode initialMode;

  const SemanticChatScreen({
    super.key,
    this.initialMode = TriageEngineMode.offlineVector128D,
  });

  @override
  State<SemanticChatScreen> createState() => _SemanticChatScreenState();
}

class _SemanticChatScreenState extends State<SemanticChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<SemanticChatMessage> _messages = [];
  bool _isProcessing = false;
  late TriageEngineMode _selectedEngine;

  // Sample indirect queries for Vector Engine
  static const List<String> _quickSemanticSamples = [
    'Slumped forward with cold sweat',
    'Two puncture pinpricks in tall grass',
    'Wheezing and gasping for breath',
    'Arm bent at unnatural angle, bone visible',
    'Hot oil spilled, skin peeling and blistering',
    'Face drooping on one side and slurring',
    'Crop pesticide swallowed, frothing at mouth',
    'Stopped sweating in hot sun, talking gibberish',
    'Spurting bright red blood from deep arm cut',
  ];

  @override
  void initState() {
    super.initState();
    _selectedEngine = widget.initialMode;
    _seedWelcomeMessage();
  }

  void _seedWelcomeMessage() {
    _messages.add(
      SemanticChatMessage(
        id: 'welcome_vector',
        text: '👋 Welcome to NeuroSymptom AI!\n\n'
            'I analyze indirect, conversational symptom descriptions entirely offline using 128-dimensional dense vector embeddings and cosine similarity matching.\n\n'
            'Describe how the patient looks or behaves, or tap any quick sample below.',
        isUser: false,
        timestamp: DateTime.now(),
      ),
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        if (animate) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        } else {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      }
    });
  }

  Future<void> _handleUserSubmission(String rawText) async {
    final query = rawText.trim();
    if (query.isEmpty || _isProcessing) return;

    _textController.clear();
    setState(() {
      _messages.add(
        SemanticChatMessage(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          text: query,
          isUser: true,
          timestamp: DateTime.now(),
        ),
      );
      _isProcessing = true;
    });
    _scrollToBottom();

    // Small microtask to allow UI frame render
    await Future.delayed(const Duration(milliseconds: 150));


    // Execute sub-millisecond offline semantic vector matching
    final matchResult = NeuroSemanticVectorEngine.instance.matchEmergencyQuery(query);

    setState(() {
      _isProcessing = false;
      _messages.add(
        SemanticChatMessage(
          id: (DateTime.now().millisecondsSinceEpoch + 1).toString(),
          text: matchResult.isOutOfDomain
              ? (matchResult.conversationalFallback ?? 'Conversational assistant response')
              : 'Semantic vector analysis complete for: "$query"',
          isUser: false,
          timestamp: DateTime.now(),
          semanticResult: matchResult,
        ),
      );
    });
    _scrollToBottom();
  }

  Future<void> _callEmergencyAmbulance() async {
    final uri = Uri.parse('tel:108');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isVector = _selectedEngine == TriageEngineMode.offlineVector128D;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A), // Dark slate / cyber navy
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.psychology, color: Color(0xFF38BDF8), size: 22),
                SizedBox(width: 8),
                Text(
                  'NeuroSymptom AI',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: isVector ? const Color(0xFF10B981) : const Color(0xFF38BDF8),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'Offline Vector Engine (128-Dim) • No Cloud',
                  style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                ),
              ],
            ),
          ],
        ),
        backgroundColor: const Color(0xFF1E293B),
        elevation: 2,
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            tooltip: 'Clear Chat',
            icon: const Icon(Icons.refresh, color: Color(0xFF94A3B8)),
            onPressed: () {
              setState(() {
                _messages.clear();
                _seedWelcomeMessage();
              });
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Selectable Mode Switcher Toggle
          _buildEngineModeToggle(),

          // Offline Diagnostics Pill Bar
          _buildEngineStatusPill(),

          // Messages list
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final message = _messages[index];
                if (message.isUser) {
                  return _buildUserBubble(message);
                } else if (message.semanticResult != null) {
                  if (message.semanticResult!.isOutOfDomain) {
                    return _buildOodConversationalCard(message);
                  }
                  return _buildSemanticResultCard(message);
                } else {
                  return _buildSystemBubble(message);
                }
              },
            ),
          ),

          // Quick Samples Carousel
          _buildQuickSamplesChips(),

          // Input Bar
          _buildInputBar(),
        ],
      ),
    );
  }

  /// Dedicated 128-Dimensional Vector AI Header Badge
  Widget _buildEngineModeToggle() {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 8, 14, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF064E3B).withOpacity(0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF10B981), width: 1.2),
      ),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.hub_outlined, size: 16, color: Color(0xFF6EE7B7)),
          SizedBox(width: 8),
          Flexible(
            child: Text(
              'NeuroSymptom AI • 128-Dimensional Vector Space (100% Offline)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Color(0xFF6EE7B7),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEngineStatusPill() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B),
        border: Border(
          bottom: BorderSide(color: Color(0xFF334155), width: 1),
        ),
      ),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.hub_outlined,
            color: Color(0xFF10B981),
            size: 15,
          ),
          SizedBox(width: 8),
          Flexible(
            child: Text(
              '4-Layer Architecture • Top-3 Ranked Match • OOD Filter • 128-Dim Space',
              style: TextStyle(
                color: Color(0xFFCBD5E1),
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUserBubble(SemanticChatMessage msg) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.only(top: 8, bottom: 8, left: 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF2563EB),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(4),
            bottomLeft: Radius.circular(16),
            bottomRight: Radius.circular(16),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          msg.text,
          style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.3),
        ),
      ),
    );
  }

  Widget _buildSystemBubble(SemanticChatMessage msg) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(top: 8, bottom: 8, right: 32),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF334155)),
        ),
        child: Text(
          msg.text,
          style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 14, height: 1.4),
        ),
      ),
    );
  }

  /// Layer 1: Out-of-Domain (OOD) Conversational Bubble
  Widget _buildOodConversationalCard(SemanticChatMessage msg) {
    final result = msg.semanticResult;
    final fallbackText = result?.conversationalFallback ?? msg.text;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF475569)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.info_outline, color: Color(0xFF38BDF8), size: 16),
              SizedBox(width: 6),
              Text(
                'Conversational Assistant (OOD Filter)',
                style: TextStyle(
                  color: Color(0xFF38BDF8),
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            fallbackText,
            style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.emergencyRed,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: _callEmergencyAmbulance,
              icon: const Icon(Icons.phone_in_talk, size: 16),
              label: const Text('Call 108 Emergency Ambulance', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  /// Layer 4: Semantic Match Result Card with Top-3 Ranked Differential Support (Vector Engine)
  Widget _buildSemanticResultCard(SemanticChatMessage msg) {
    final result = msg.semanticResult!;
    final category = result.category;
    final isHigh = result.isHighConfidence;

    final badgeColor = isHigh ? const Color(0xFF10B981) : const Color(0xFFF59E0B);
    final borderColor = isHigh ? const Color(0xFF059669) : const Color(0xFFD97706);
    final cardBg = isHigh ? const Color(0xFF064E3B).withOpacity(0.4) : const Color(0xFF451A03).withOpacity(0.4);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: borderColor.withOpacity(0.25),
            blurRadius: 12,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Badge Bar
            Row(
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: badgeColor.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: badgeColor, width: 1),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isHigh ? Icons.check_circle : Icons.warning_amber_rounded,
                          color: badgeColor,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            result.badgeText,
                            style: TextStyle(
                              color: badgeColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Score: ${result.matchPercentage.toStringAsFixed(1)}%',
                  style: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Warning Flag for Low Confidence (<60%)
            if (result.isLowConfidence) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFB45309).withOpacity(0.3),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFF59E0B)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: Color(0xFFF59E0B), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '[LOW CONFIDENCE MATCH - ${result.matchPercentage.toStringAsFixed(0)}%] - Please verify symptoms manually',
                            style: const TextStyle(
                              color: Color(0xFFFDE68A),
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            result.warningFlag,
                            style: const TextStyle(
                              color: Color(0xFFFDE68A),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Top 3 Ranked Differential Diagnoses Section (Layer 4)
            if (result.topRankedMatches.isNotEmpty) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A).withOpacity(0.7),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF475569)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.format_list_numbered_rounded,
                          color: isHigh ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isHigh
                              ? 'TOP 3 RANKED MATCHES (SEEDED CANDIDATES)'
                              : 'TOP 3 RANKED MATCHES (DIFFERENTIAL TRIAGE)',
                          style: TextStyle(
                            color: isHigh ? const Color(0xFFA7F3D0) : const Color(0xFFFDE68A),
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isHigh
                          ? 'Primary condition confirmed. Alternative candidates ranked below:'
                          : 'Multiple conditions share overlapping signs. Compare the top 3 candidates:',
                      style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                    ),
                    const SizedBox(height: 10),
                    ...result.topRankedMatches.map((cand) {
                      final isRank1 = cand.rank == 1;
                      final rankColor = isRank1
                          ? (isHigh ? const Color(0xFF10B981) : const Color(0xFFF59E0B))
                          : (cand.rank == 2 ? const Color(0xFF38BDF8) : const Color(0xFF94A3B8));

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isRank1 ? rankColor.withOpacity(0.8) : const Color(0xFF334155),
                            width: isRank1 ? 1.5 : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: rankColor.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: rankColor, width: 1),
                              ),
                              child: Text(
                                '#${cand.rank}',
                                style: TextStyle(
                                  color: rankColor,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cand.categoryName,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: (cand.matchPercentage / 100.0).clamp(0.0, 1.0),
                                      backgroundColor: const Color(0xFF334155),
                                      valueColor: AlwaysStoppedAnimation<Color>(rankColor),
                                      minHeight: 4,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              '${cand.matchPercentage.toStringAsFixed(0)}%',
                              style: TextStyle(
                                color: rankColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(width: 8),
                            InkWell(
                              onTap: () {
                                final guide = cand.guideId ?? cand.categoryId;
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => FirstAidDetailScreen(guideId: guide),
                                  ),
                                );
                              },
                              borderRadius: BorderRadius.circular(6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0F172A),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFF475569)),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.menu_book, color: Color(0xFF38BDF8), size: 12),
                                    SizedBox(width: 4),
                                    Text(
                                      'Guide',
                                      style: TextStyle(color: Color(0xFF38BDF8), fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ],
                ),
              ),
            ],

            // Category Name & Title
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.emergencyRed.withOpacity(0.2),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppTheme.emergencyRed),
                  ),
                  child: const Icon(
                    Icons.medical_services_rounded,
                    color: AppTheme.emergencyRed,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Mapped Category: ${category.name}',
                        style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Clinical Warning
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '⚠️ ${category.warning}',
                style: const TextStyle(
                  color: Color(0xFFE2E8F0),
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  height: 1.3,
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Immediate First-Aid Life-Saving Actions
            const Text(
              'IMMEDIATE LIFE-SAVING ACTIONS:',
              style: TextStyle(
                color: Color(0xFFF87171),
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),
            ...category.actions.map(
              (action) => Padding(
                padding: const EdgeInsets.only(bottom: 6.0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('• ', style: TextStyle(color: Color(0xFF38BDF8), fontSize: 16)),
                    Expanded(
                      child: Text(
                        action,
                        style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.3),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Semantic Themes Detected
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: result.detectedSemanticThemes.map((theme) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFF475569)),
                  ),
                  child: Text(
                    '🔍 $theme',
                    style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),

            // Action Buttons: Call 108 & Open Full First Aid Guide
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.emergencyRed,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: _callEmergencyAmbulance,
                    icon: const Icon(Icons.phone_in_talk, size: 16),
                    label: const Text('Call 108', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF38BDF8),
                      side: const BorderSide(color: Color(0xFF38BDF8)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => FirstAidDetailScreen(guideId: category.guideId),
                        ),
                      );
                    },
                    icon: const Icon(Icons.menu_book, size: 16),
                    label: const Text('Open Guide', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Expandable Semantic Ranked Matrix
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: Material(
                color: Colors.transparent,
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  collapsedIconColor: const Color(0xFF94A3B8),
                  iconColor: const Color(0xFF38BDF8),
                  title: const Text(
                    'Vector Similarity Matrix (All 9 Categories)',
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
                  ),
                  children: result.allRankedCategories.take(5).map((candidate) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4.0),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 140,
                            child: Text(
                              candidate.categoryName,
                              style: const TextStyle(color: Colors.white70, fontSize: 11),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: (candidate.matchPercentage / 100.0).clamp(0.0, 1.0),
                                backgroundColor: const Color(0xFF334155),
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  candidate.isAboveThreshold
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFFF59E0B),
                                ),
                                minHeight: 6,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${candidate.matchPercentage.toStringAsFixed(0)}%',
                            style: const TextStyle(
                              color: Color(0xFFCBD5E1),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickSamplesChips() {
    final samples = _quickSemanticSamples;

    return Container(
      height: 44,
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: samples.length,
        itemBuilder: (context, index) {
          final sample = samples[index];
          return Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: ActionChip(
              backgroundColor: const Color(0xFF1E293B),
              side: const BorderSide(color: Color(0xFF334155)),
              label: Text(
                sample,
                style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 12),
              ),
              onPressed: () => _handleUserSubmission(sample),
            ),
          );
        },
      ),
    );
  }

  Widget _buildInputBar() {
    final isVector = _selectedEngine == TriageEngineMode.offlineVector128D;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B),
        border: Border(
          top: BorderSide(color: Color(0xFF334155), width: 1),
        ),
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _textController,
                style: const TextStyle(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  hintText: isVector
                      ? 'Type indirect symptoms (e.g., slumped in chair)...'
                      : 'Describe full clinical narrative (e.g. arm weak, no chest pain)...',
                  hintStyle: const TextStyle(color: Color(0xFF64748B), fontSize: 13),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  filled: true,
                  fillColor: const Color(0xFF0F172A),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(color: Color(0xFF334155)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(color: Color(0xFF38BDF8), width: 1.5),
                  ),
                ),
                onSubmitted: _handleUserSubmission,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              decoration: const BoxDecoration(
                color: Color(0xFF0284C7),
                shape: BoxShape.circle,
              ),
              child: IconButton(
                icon: _isProcessing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                onPressed: _isProcessing
                    ? null
                    : () => _handleUserSubmission(_textController.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
