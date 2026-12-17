import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../core/database/db_helper.dart';
import '../../core/services/localization_service.dart';
import '../../core/services/offline_ai_agent.dart';
import '../../core/widgets/pulsing_warning_card.dart';
import 'first_aid_detail_screen.dart';

class FirstAidScreen extends StatefulWidget {
  final String? initialTriageCategory;
  const FirstAidScreen({super.key, this.initialTriageCategory});

  @override
  State<FirstAidScreen> createState() => _FirstAidScreenState();
}

class _FirstAidScreenState extends State<FirstAidScreen> {
  List<Map<String, dynamic>> _guides = [];
  final _searchController = TextEditingController();
  bool _isLoading = true;
  TriageResult? _triageResult;

  @override
  void initState() {
    super.initState();
    _loadGuides();
    if (widget.initialTriageCategory != null) {
      _search(widget.initialTriageCategory!);
    }
  }

  Future<void> _loadGuides() async {
    final list = await DBHelper.instance.getFirstAidGuides();
    setState(() {
      _guides = list;
      _isLoading = false;
    });
  }

  Future<void> _search(String query) async {
    if (query.isEmpty) {
      _loadGuides();
      setState(() {
        _triageResult = null;
      });
      return;
    }
    
    // Perform local AI inference classification
    final triage = OfflineAiAgent.instance.classifySymptom(query);

    final results = await DBHelper.instance.searchFirstAid(query);
    setState(() {
      _guides = results;
      // Enforce the 60% confidence threshold:
      // display matches >= 60% normally, and for scores < 60%, render the best-guess
      // category card accompanied by a clear warning flag rather than blocking the user.
      if (triage != null && !triage.isUnknown) {
        _triageResult = triage;
      } else {
        _triageResult = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        // Offline Search Panel
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: TextField(
            controller: _searchController,
            onChanged: _search,
            decoration: InputDecoration(
              hintText: 'Search offline first aid (e.g. snake, CPR)...',
              prefixIcon: const Icon(Icons.search, color: AppTheme.primaryBlue),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        _search('');
                      },
                    )
                  : null,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12.0)),
              filled: true,
              fillColor: theme.brightness == Brightness.dark ? const Color(0xFF1E1E1E) : Colors.white,
            ),
          ),
        ),

        if (_triageResult != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: PulsingWarningCard(
              title: _triageResult!.confidence >= 0.60
                  ? 'VERIFIED MEDICAL RESPONSE (${(_triageResult!.confidence * 100).toStringAsFixed(0)}% MATCH)'
                  : '⚠️ Low Confidence Match — Please verify symptoms manually (${(_triageResult!.confidence * 100).toStringAsFixed(0)}% MATCH)',
              icon: _triageResult!.confidence >= 0.60
                  ? Icons.verified_user_rounded
                  : Icons.warning_amber_rounded,
              warningText: _triageResult!.warning,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _triageResult!.title,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const Divider(height: 16),
                  const Text(
                    'IMMEDIATE ACTIONS:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey),
                  ),
                  const SizedBox(height: 6),
                  ..._triageResult!.actions.map((act) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3.0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('• ', style: TextStyle(fontWeight: FontWeight.bold)),
                            Expanded(child: Text(act, style: const TextStyle(fontSize: 14))),
                          ],
                        ),
                      )),
                  const SizedBox(height: 12),
                  if (_triageResult!.guideId.isNotEmpty)
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => FirstAidDetailScreen(
                              guideId: _triageResult!.guideId,
                              initialGuide: DBHelper.instance.getMemoryGuide(_triageResult!.guideId) ??
                                  LocalizationController.instance.getGuide(_triageResult!.guideId),
                            ),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.emergencyRed,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        elevation: 2,
                      ),
                      icon: const Icon(Icons.volume_up, size: 20),
                      label: const Text(
                        'LAUNCH DETAILED VOICE GUIDANCE',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
            ),
          ),

        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _guides.isEmpty
                  ? const Center(child: Text('No matching offline guides found.'))
                  : ListView.builder(
                      itemCount: _guides.length,
                      itemBuilder: (context, index) {
                        final guide = _guides[index];
                        return Card(
                          margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: AppTheme.primaryBlue.withOpacity(0.1),
                              child: Icon(_getIcon(guide['id']), color: AppTheme.primaryBlue),
                            ),
                            title: Text(
                              guide['category'],
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            subtitle: Text(
                              guide['title'],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => FirstAidDetailScreen(
                                    guideId: guide['id'],
                                    initialGuide: guide,
                                  ),
                                ),
                              );
                            },
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  IconData _getIcon(String id) {
    switch (id) {
      case 'snake_bite':
        return Icons.pets;
      case 'heart_attack':
        return Icons.favorite;
      case 'cpr':
        return Icons.favorite_border;
      case 'pregnancy_emergency':
        return Icons.child_care;
      case 'bleeding':
        return Icons.bloodtype;
      default:
        return Icons.medical_services_outlined;
    }
  }
}
