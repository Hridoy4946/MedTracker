import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../services/ai_assistant_service.dart';
import '../services/pdf_export_service.dart';
import '../theme/app_theme.dart';

class InsightsScreen extends StatefulWidget {
  final AiAssistantService? aiAssistantService;

  const InsightsScreen({
    super.key,
    this.aiAssistantService,
  });

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  late final AiAssistantService _aiService;
  final TextEditingController _chatController = TextEditingController();
  final ScrollController _chatScrollController = ScrollController();
  final List<AiChatMessage> _chatMessages = [];

  bool _exportingPdf = false;
  bool _thinkingAi = false;

  @override
  void initState() {
    super.initState();
    _aiService = widget.aiAssistantService ?? AiAssistantService();
    _chatMessages.add(
      AiChatMessage(
        text: 'Hello! I am your MedTracker AI Assistant. Ask me about remaining doses, low-stock refills, 7-day adherence trends, or medical shorthand.',
        isUser: false,
      ),
    );
  }

  @override
  void dispose() {
    _chatController.dispose();
    _chatScrollController.dispose();
    super.dispose();
  }

  Future<void> _exportPdf(BuildContext context, AppProvider provider) async {
    if (provider.currentUser == null) return;
    setState(() => _exportingPdf = true);

    final messenger = ScaffoldMessenger.of(context);

    try {
      await PdfExportService.exportAndShareReport(
        user: provider.currentUser!,
        linkedPatient: provider.linkedPatient,
        complianceRate: provider.complianceRate,
        totalDueToday: provider.totalDueToday,
        totalTakenToday: provider.totalTakenToday,
        schedules: provider.todaySchedules,
        inventoryItems: provider.inventoryItems,
        weeklyTrend: provider.weeklyAdherenceTrend,
      );
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Could not generate PDF report: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _exportingPdf = false);
      }
    }
  }

  Future<void> _handleSendMessage(AppProvider provider, [String? presetQuery]) async {
    final text = (presetQuery ?? _chatController.text).trim();
    if (text.isEmpty || provider.currentUser == null) return;

    if (presetQuery == null) {
      _chatController.clear();
    }

    setState(() {
      _chatMessages.add(AiChatMessage(text: text, isUser: true));
      _thinkingAi = true;
    });

    _scrollToBottom();

    try {
      final response = await _aiService.askAssistant(
        query: text,
        user: provider.currentUser!,
        linkedPatient: provider.linkedPatient,
        complianceRate: provider.complianceRate,
        totalDueToday: provider.totalDueToday,
        totalTakenToday: provider.totalTakenToday,
        schedules: provider.todaySchedules,
        inventoryItems: provider.inventoryItems,
        weeklyTrend: provider.weeklyAdherenceTrend,
      );

      if (!mounted) return;
      setState(() {
        _chatMessages.add(AiChatMessage(text: response, isUser: false));
        _thinkingAi = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _chatMessages.add(
          AiChatMessage(
            text: 'I am currently unable to reach the AI assistant. Please check your network connection.\n\n${AiAssistantService.medicalDisclaimer}',
            isUser: false,
          ),
        );
        _thinkingAi = false;
      });
    }

    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScrollController.hasClients) {
        _chatScrollController.animateTo(
          _chatScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final items = provider.inventoryItems;
    final weeklyTrend = provider.weeklyAdherenceTrend;

    double avgRate = 0.0;
    if (weeklyTrend.isNotEmpty) {
      final totalSum = weeklyTrend.fold<double>(0.0, (sum, item) => sum + item.rate);
      avgRate = totalSum / weeklyTrend.length;
    }

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'A clearer picture of you',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Stay stocked. See how far you\'ve come.',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Export Doctor PDF',
                  onPressed: _exportingPdf ? null : () => _exportPdf(context, provider),
                  icon: const Icon(Icons.picture_as_pdf_rounded, color: AppTheme.emerald, size: 28),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // AI Medication & Adherence Chatbot Section
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.cardDark,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppTheme.emerald.withValues(alpha: 0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Row(
                          children: [
                            Icon(Icons.auto_awesome_rounded, color: AppTheme.emerald, size: 22),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'MedTracker AI Assistant',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppTheme.emeraldMuted,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'READ-ONLY CONTEXT',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppTheme.emerald),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Quick Prompt Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ActionChip(
                          avatar: const Icon(Icons.schedule_rounded, size: 14, color: AppTheme.emerald),
                          label: const Text('Remaining doses today', style: TextStyle(fontSize: 11)),
                          backgroundColor: AppTheme.cardElevated,
                          side: const BorderSide(color: AppTheme.borderDark),
                          onPressed: _thinkingAi ? null : () => _handleSendMessage(provider, 'Remaining doses today'),
                        ),
                        const SizedBox(width: 6),
                        ActionChip(
                          avatar: const Icon(Icons.inventory_2_outlined, size: 14, color: AppTheme.amber),
                          label: const Text('Low-stock medicines', style: TextStyle(fontSize: 11)),
                          backgroundColor: AppTheme.cardElevated,
                          side: const BorderSide(color: AppTheme.borderDark),
                          onPressed: _thinkingAi ? null : () => _handleSendMessage(provider, 'Low-stock medicines'),
                        ),
                        const SizedBox(width: 6),
                        ActionChip(
                          avatar: const Icon(Icons.show_chart_rounded, size: 14, color: AppTheme.emerald),
                          label: const Text('7-day adherence summary', style: TextStyle(fontSize: 11)),
                          backgroundColor: AppTheme.cardElevated,
                          side: const BorderSide(color: AppTheme.borderDark),
                          onPressed: _thinkingAi ? null : () => _handleSendMessage(provider, '7-day adherence summary'),
                        ),
                        const SizedBox(width: 6),
                        ActionChip(
                          avatar: const Icon(Icons.help_outline_rounded, size: 14, color: AppTheme.emerald),
                          label: const Text('Shorthand & meal timing help', style: TextStyle(fontSize: 11)),
                          backgroundColor: AppTheme.cardElevated,
                          side: const BorderSide(color: AppTheme.borderDark),
                          onPressed: _thinkingAi ? null : () => _handleSendMessage(provider, 'Shorthand & meal timing help'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Message History Box
                  Container(
                    height: 190,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.bgDark,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.borderDark),
                    ),
                    child: ListView.builder(
                      controller: _chatScrollController,
                      itemCount: _chatMessages.length,
                      itemBuilder: (context, index) {
                        final msg = _chatMessages[index];
                        return Align(
                          alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            constraints: const BoxConstraints(maxWidth: 280),
                            decoration: BoxDecoration(
                              color: msg.isUser ? AppTheme.emerald : AppTheme.cardElevated,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              msg.text,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.35,
                                color: msg.isUser ? const Color(0xFF062117) : AppTheme.textPrimary,
                                fontWeight: msg.isUser ? FontWeight.w600 : FontWeight.w400,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Free Text Input Bar
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _chatController,
                          enabled: !_thinkingAi,
                          style: const TextStyle(fontSize: 13),
                          onSubmitted: (_) => _handleSendMessage(provider),
                          decoration: const InputDecoration(
                            hintText: 'Ask AI about your doses or stock...',
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: AppTheme.emerald,
                          foregroundColor: const Color(0xFF062117),
                        ),
                        onPressed: _thinkingAi ? null : () => _handleSendMessage(provider),
                        icon: _thinkingAi
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF062117)),
                              )
                            : const Icon(Icons.send_rounded, size: 18),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Weekly Adherence Trend Widget
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppTheme.cardDark,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppTheme.borderDark),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          '7-Day Adherence Trend',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.emeraldMuted,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${(avgRate * 100).round()}% avg',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.emerald,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 125,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: weeklyTrend.map((metric) {
                        final date = DateTime.parse(metric.date);
                        final dayName = DateFormat('EEE').format(date);
                        final isToday = DateFormat('yyyy-MM-dd').format(DateTime.now()) == metric.date;

                        return Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              metric.totalDue == 0 ? '-' : '${(metric.rate * 100).round()}%',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: metric.rate > 0 ? AppTheme.emerald : AppTheme.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              width: 22,
                              height: (65 * metric.rate).clamp(8.0, 65.0),
                              decoration: BoxDecoration(
                                color: isToday
                                    ? AppTheme.emerald
                                    : (metric.rate > 0 ? AppTheme.emeraldMuted : AppTheme.borderDark),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              dayName,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                                color: isToday ? AppTheme.emerald : AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Medicine Cabinet Section
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.cardDark,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppTheme.borderDark),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Your medicine cabinet',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${items.length} active',
                        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (items.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: AppTheme.cardElevated,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.inventory_2_outlined, color: AppTheme.textSecondary, size: 36),
                          SizedBox(height: 8),
                          Text(
                            'Medicine cabinet is empty',
                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Scan a prescription to track pill counts, low stock alerts, and quick refills.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                          ),
                        ],
                      ),
                    )
                  else
                    ...items.map((item) {
                      final count = item['current_pill_count'] as int;
                      final threshold = item['low_stock_threshold'] as int;
                      final isLow = count <= threshold;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.cardElevated,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item['medicine_name'] as String,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${item['dosage']} · $count tablets left',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: isLow ? AppTheme.amberMuted : AppTheme.emeraldMuted,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                isLow ? 'Low stock' : 'In stock',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isLow ? AppTheme.amber : AppTheme.emerald,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(48, 44),
                                padding: const EdgeInsets.symmetric(horizontal: 10),
                              ),
                              onPressed: () async {
                                await provider.refillMedication(item['id'] as int, 15);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context)
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(
                                      SnackBar(
                                        content: Text('Added 15 pills to ${item['medicine_name']}'),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                }
                              },
                              child: const Text('+15', style: TextStyle(color: AppTheme.emerald, fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Doctor PDF Export Section
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppTheme.cardDark,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppTheme.borderDark),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Export Clinical Report',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Generate a formatted PDF summary of active prescriptions, dose compliance, and pill stock for your doctor.',
                    style: TextStyle(fontSize: 12, color: AppTheme.textSecondary, height: 1.35),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.emerald,
                        foregroundColor: const Color(0xFF062117),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _exportingPdf ? null : () => _exportPdf(context, provider),
                      icon: _exportingPdf
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2.2, color: Color(0xFF062117)),
                            )
                          : const Icon(Icons.picture_as_pdf_rounded),
                      label: Text(
                        _exportingPdf ? 'Generating PDF...' : 'Export Doctor PDF Report',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}