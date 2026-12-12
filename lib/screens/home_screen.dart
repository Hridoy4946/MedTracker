import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';

class HomeScreen extends StatefulWidget {
  final ValueChanged<int> onNavigateTab;

  const HomeScreen({super.key, required this.onNavigateTab});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _linkPatientController = TextEditingController();
  bool _linking = false;

  @override
  void dispose() {
    _linkPatientController.dispose();
    super.dispose();
  }

  Future<void> _linkPatient() async {
    final text = _linkPatientController.text.trim();
    final patientId = int.tryParse(text);
    if (patientId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid numeric Patient ID.')),
      );
      return;
    }

    setState(() => _linking = true);
    final error = await context.read<AppProvider>().linkPatientToCaregiver(patientId);
    if (!mounted) return;
    setState(() => _linking = false);

    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error)),
      );
    } else {
      _linkPatientController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Successfully linked patient account!')),
      );
    }
  }

  void _showAccountDetailsSheet(BuildContext context, AppProvider provider) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.cardDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) {
        return ChangeNotifierProvider<AppProvider>.value(
          value: provider,
          child: Consumer<AppProvider>(
            builder: (context, p, child) {
              final user = p.currentUser;
              final userName = (user?['name'] as String?) ?? 'Alex';
              final userEmail = (user?['email'] as String?) ?? '';
              final role = (user?['role'] as String?) ?? 'Patient';
              final userId = user?['id'] as int? ?? 0;
              final activePatientId = p.activePatientId;
              final linkedCaregiver = p.linkedCaregiver;
              final linkedPatient = p.linkedPatient;
              final alertsEnabled = p.getCaregiverAlertEnabled(activePatientId);

              return Container(
                padding: const EdgeInsets.all(22),
                constraints: const BoxConstraints(maxHeight: 520),
                child: ListView(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.badge_outlined, color: AppTheme.emerald, size: 22),
                            SizedBox(width: 8),
                            Text(
                              'Account Details',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: AppTheme.emeraldMuted,
                          child: Text(
                            userName.isNotEmpty ? userName[0].toUpperCase() : 'A',
                            style: const TextStyle(
                              color: AppTheme.emerald,
                              fontWeight: FontWeight.bold,
                              fontSize: 22,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                userName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                userEmail,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: role == 'Patient' ? AppTheme.emeraldMuted : AppTheme.amberMuted,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      role.toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: role == 'Patient' ? AppTheme.emerald : AppTheme.amber,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'ID: #$userId',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.emerald),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Divider(color: AppTheme.borderDark),
                    const SizedBox(height: 14),

                    // Linked Caregiver Info (for Patient) or Linked Patient Info (for Caregiver)
                    if (role == 'Patient') ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.cardElevated,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: linkedCaregiver != null ? AppTheme.emerald.withValues(alpha: 0.5) : AppTheme.borderDark,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  linkedCaregiver != null ? Icons.verified_user_outlined : Icons.person_off_outlined,
                                  color: linkedCaregiver != null ? AppTheme.emerald : AppTheme.textSecondary,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    linkedCaregiver != null ? 'LINKED CAREGIVER' : 'NO CAREGIVER LINKED YET',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: linkedCaregiver != null ? AppTheme.emerald : AppTheme.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            if (linkedCaregiver != null) ...[
                              Text(
                                linkedCaregiver['name'] as String? ?? 'Caregiver',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Email: ${linkedCaregiver['email']}',
                                style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                              ),
                            ] else ...[
                              Text(
                                'Share your Patient ID (#$userId) with your caregiver so they can link to your profile and monitor your routine.',
                                style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary, height: 1.35),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.cardElevated,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: linkedPatient != null ? AppTheme.emerald.withValues(alpha: 0.5) : AppTheme.amber.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  linkedPatient != null ? Icons.favorite_rounded : Icons.warning_amber_rounded,
                                  color: linkedPatient != null ? AppTheme.emerald : AppTheme.amber,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    linkedPatient != null ? 'MANAGED PATIENT PROFILE' : 'NO PATIENT LINKED YET',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: linkedPatient != null ? AppTheme.emerald : AppTheme.amber,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            if (linkedPatient != null) ...[
                              Text(
                                '${linkedPatient['name']} (Patient ID: #${linkedPatient['id']})',
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Email: ${linkedPatient['email']}',
                                style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                              ),
                            ] else ...[
                              const Text(
                                'Use the Home screen linking card to enter your patient\'s numeric Patient ID.',
                                style: TextStyle(fontSize: 12, color: AppTheme.textSecondary, height: 1.35),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),

                    // Caregiver Alert Preferences Toggle
                    Material(
                    color: AppTheme.cardElevated,
                    borderRadius: BorderRadius.circular(14),
                    child: SwitchListTile(
                      activeThumbColor: AppTheme.emerald,
                      activeTrackColor: AppTheme.emeraldMuted,
                      title: Text(
                        'Caregiver Alerts for Patient ID #$activePatientId',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                      ),
                        subtitle: Text(
                          linkedCaregiver != null
                              ? 'Enable automated adherence and low-stock alerts for ${linkedCaregiver['name']}'
                              : 'Enable caregiver alert preferences (Preference saved for Patient ID #$activePatientId)',
                          style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                        ),
                        value: alertsEnabled,
                        onChanged: (val) => p.setCaregiverAlertEnabled(activePatientId, val),
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.redAccent),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () {
                          Navigator.pop(context);
                          p.logout();
                        },
                        icon: const Icon(Icons.logout_rounded, color: Colors.redAccent, size: 18),
                        label: const Text(
                          'Sign Out',
                          style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  void _showRemindersSheet(BuildContext context, AppProvider provider) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.cardDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final schedules = provider.todaySchedules;
        return Container(
          padding: const EdgeInsets.all(20),
          constraints: const BoxConstraints(maxHeight: 450),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Today\'s Dose Reminders',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, color: AppTheme.textSecondary),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (schedules.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      'No dose reminders scheduled for today.',
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.builder(
                    itemCount: schedules.length,
                    itemBuilder: (context, index) {
                      final item = schedules[index];
                      final time24 = (item['scheduled_time'] as String).split(' ').last;
                      final time12 = AppTheme.formatTime12Hour(time24);
                      final status = item['status'] as String;
                      final isTaken = status == 'Taken';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.cardElevated,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isTaken ? Icons.check_circle_rounded : Icons.schedule_rounded,
                              color: isTaken ? AppTheme.emerald : AppTheme.amber,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item['medicine_name'] as String,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${item['dosage']} · $time12',
                                    style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: isTaken ? AppTheme.emeraldMuted : AppTheme.amberMuted,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                status,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isTaken ? AppTheme.emerald : AppTheme.amber,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final user = provider.currentUser;
    final userName = (user?['name'] as String?) ?? 'Alex';
    final role = (user?['role'] as String?) ?? 'Patient';
    final userId = user?['id'] as int? ?? 0;
    final dateLabel = DateFormat('EEEE, d MMMM').format(DateTime.now());
    final rate = provider.complianceRate;
    final linkedPatient = provider.linkedPatient;
    final hasMedications = provider.inventoryItems.isNotEmpty || provider.todaySchedules.isNotEmpty;
    final pendingCount = provider.todaySchedules.where((s) => s['status'] == 'Pending').length;

    Map<String, dynamic>? nextPending;
    for (final row in provider.todaySchedules) {
      if (row['status'] != 'Taken') {
        nextPending = row;
        break;
      }
    }

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: provider.refreshAllData,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Account details',
                      child: Tooltip(
                        message: 'Account details',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _showAccountDetailsSheet(context, provider),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 22,
                                  backgroundColor: AppTheme.emeraldMuted,
                                  child: Text(
                                    userName.isNotEmpty ? userName[0].toUpperCase() : 'A',
                                    style: const TextStyle(
                                      color: AppTheme.emerald,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 18,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Hello, $userName ($role)',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                      ),
                                      Text(
                                        role == 'Patient'
                                            ? 'Patient ID: #$userId  ·  $dateLabel'
                                            : 'Caregiver Account  ·  $dateLabel',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _AnimatedNotificationBell(
                    pendingCount: pendingCount,
                    onTap: () => _showRemindersSheet(context, provider),
                  ),
                  IconButton(
                    tooltip: 'Sign out',
                    onPressed: () => provider.logout(),
                    icon: const Icon(Icons.logout_rounded, color: AppTheme.textSecondary),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (role == 'Caregiver') ...[
                if (linkedPatient != null)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.cardDark,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.emerald.withValues(alpha: 0.6)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.favorite_rounded, color: AppTheme.emerald, size: 16),
                            SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'LINKED PATIENT PROFILE',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.emerald,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${linkedPatient['name']} (Patient ID: #${linkedPatient['id']})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Email: ${linkedPatient['email']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.cardDark,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.amber.withValues(alpha: 0.6)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.warning_amber_rounded, color: AppTheme.amber, size: 16),
                            SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'NO LINKED PATIENT YET',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.amber,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Enter your patient\'s ID below to monitor their daily dose schedule and pill stock.',
                          style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _linkPatientController,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  hintText: 'Enter Patient ID (e.g. 1)',
                                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTheme.amber,
                                foregroundColor: const Color(0xFF211706),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: _linking ? null : _linkPatient,
                              child: _linking
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Text('Link Patient', style: TextStyle(fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 20),
              ],
              if (!hasMedications) ...[
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppTheme.cardDark,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.emerald.withValues(alpha: 0.6)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppTheme.emeraldMuted,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.qr_code_scanner_rounded, color: AppTheme.emerald, size: 20),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              '✦ GET STARTED WITH MEDTRACKER',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.emerald,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Scan your prescription to build your plan',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Upload or capture your prescription photo to automatically generate your daily medication rhythm, dosage alerts, and pill inventory stock.',
                        style: TextStyle(fontSize: 13, color: AppTheme.textSecondary, height: 1.35),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.emerald,
                            foregroundColor: const Color(0xFF062117),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () => widget.onNavigateTab(2),
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Scan Prescription Now', style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],
              const Text(
                'Small steps. Stronger you.',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                role == 'Caregiver' && linkedPatient != null
                    ? 'Monitoring ${linkedPatient['name']}\'s daily routine.'
                    : 'You\'re building a healthier rhythm.',
                style: const TextStyle(color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppTheme.cardDark,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppTheme.borderDark),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 78,
                      height: 78,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          CircularProgressIndicator(
                            value: rate,
                            strokeWidth: 7,
                            backgroundColor: AppTheme.borderDark,
                            valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.emerald),
                          ),
                          Center(
                            child: Text(
                              '${(rate * 100).round()}%',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            role == 'Caregiver' ? 'Patient\'s compliance' : 'Today\'s compliance',
                            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            hasMedications
                                ? '${provider.totalTakenToday} of ${provider.totalDueToday} doses taken'
                                : '0 doses scheduled yet',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            hasMedications
                                ? 'Consistency is progress. Keep your streak going.'
                                : 'Scan a prescription above to start tracking adherence.',
                            style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Next due medication',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                  ),
                  TextButton(
                    onPressed: () => widget.onNavigateTab(1),
                    child: const Text('View all', style: TextStyle(color: AppTheme.emerald)),
                  ),
                ],
              ),
              if (nextPending == null)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppTheme.cardDark,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.borderDark),
                  ),
                  child: Text(
                    hasMedications
                        ? 'All scheduled doses for today are complete!'
                        : 'No active medications. Scan a prescription to set up reminders.',
                    style: TextStyle(
                      color: hasMedications ? AppTheme.emerald : AppTheme.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              else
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
                          Expanded(
                            child: Text(
                              nextPending['medicine_name'] as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppTheme.amberMuted,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              AppTheme.formatTime12Hour((nextPending['scheduled_time'] as String).split(' ').last),
                              style: const TextStyle(
                                color: AppTheme.amber,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${nextPending['dosage']} · ${nextPending['meal_timing']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppTheme.textSecondary),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.emerald,
                            foregroundColor: const Color(0xFF062117),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () => provider.markDoseStatus(
                            nextPending!['id'] as int,
                            nextPending['medication_id'] as int,
                            'Taken',
                          ),
                          icon: const Icon(Icons.check),
                          label: const Text(
                            'Mark as taken',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: _QuickActionCard(
                      icon: Icons.qr_code_scanner_rounded,
                      label: 'Scan prescription',
                      onTap: () => widget.onNavigateTab(2),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _QuickActionCard(
                      icon: Icons.calendar_today_rounded,
                      label: 'Your schedule',
                      onTap: () => widget.onNavigateTab(1),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnimatedNotificationBell extends StatefulWidget {
  final int pendingCount;
  final VoidCallback onTap;

  const _AnimatedNotificationBell({
    required this.pendingCount,
    required this.onTap,
  });

  @override
  State<_AnimatedNotificationBell> createState() => _AnimatedNotificationBellState();
}

class _AnimatedNotificationBellState extends State<_AnimatedNotificationBell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _pulseAnimation = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );

    if (widget.pendingCount > 0) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedNotificationBell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pendingCount > 0 && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (widget.pendingCount == 0 && _controller.isAnimating) {
      _controller.stop();
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    if (widget.pendingCount == 0) {
      return IconButton(
        tooltip: 'Today\'s Reminders',
        onPressed: widget.onTap,
        icon: const Icon(Icons.notifications_outlined, color: AppTheme.textSecondary),
      );
    }

    return AnimatedBuilder(
      animation: _pulseAnimation,
      builder: (context, child) {
        final opacity = disableAnimations ? 1.0 : _pulseAnimation.value;
        return IconButton(
          tooltip: 'Today\'s Reminders (${widget.pendingCount} pending)',
          onPressed: widget.onTap,
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(
                Icons.notifications_active_outlined,
                color: AppTheme.amber.withValues(alpha: opacity),
              ),
              Positioned(
                right: -4,
                top: -4,
                child: Opacity(
                  opacity: opacity,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.amber,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                    child: Text(
                      '${widget.pendingCount}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF211706),
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickActionCard({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.cardDark,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.borderDark),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppTheme.emerald),
            const SizedBox(height: 10),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}