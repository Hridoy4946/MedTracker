import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  int _selectedDayIndex = 6;

  Future<void> _pickCustomDate(BuildContext context, AppProvider provider) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: provider.selectedScheduleDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: AppTheme.emerald,
              onPrimary: Color(0xFF062117),
              surface: AppTheme.cardDark,
              onSurface: AppTheme.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null && mounted) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final pickedDate = DateTime(picked.year, picked.month, picked.day);
      final diff = today.difference(pickedDate).inDays;

      if (diff >= 0 && diff < 7) {
        setState(() => _selectedDayIndex = 6 - diff);
      } else {
        setState(() => _selectedDayIndex = -1);
      }
      await provider.setSelectedScheduleDate(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppProvider>();
    final now = DateTime.now();
    final weekDays = List.generate(7, (i) => now.subtract(Duration(days: 6 - i)));
    final schedules = provider.selectedDateSchedules;
    final selectedDate = provider.selectedScheduleDate;
    final selectedDateStr = DateFormat('EEEE, d MMM').format(selectedDate).toUpperCase();
    final totalTaken = schedules.where((s) => s['status'] == 'Taken').length;
    final totalDue = schedules.length;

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
                        'Your daily rhythm',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'A little consistency goes a long way.',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Pick date',
                  onPressed: () => _pickCustomDate(context, provider),
                  icon: const Icon(Icons.calendar_month_rounded, color: AppTheme.emerald, size: 28),
                ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 68,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(weekDays.length, (index) {
                  final day = weekDays[index];
                  final selected = index == _selectedDayIndex;
                  return Expanded(
                    child: GestureDetector(
                      onTap: () {
                        setState(() => _selectedDayIndex = index);
                        provider.setSelectedScheduleDate(day);
                      },
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: selected ? AppTheme.emerald : AppTheme.cardDark,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected ? AppTheme.emerald : AppTheme.borderDark,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              DateFormat('E').format(day).substring(0, 1),
                              style: TextStyle(
                                fontSize: 12,
                                color: selected ? const Color(0xFF062117) : AppTheme.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${day.day}',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: selected ? const Color(0xFF062117) : AppTheme.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    selectedDateStr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$totalTaken of $totalDue doses taken',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.emerald,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (schedules.isEmpty)
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: AppTheme.cardDark,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppTheme.borderDark),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.calendar_today_outlined, size: 42, color: AppTheme.textSecondary),
                    const SizedBox(height: 12),
                    Text(
                      'No doses for ${DateFormat('MMM d').format(selectedDate)}',
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'No medication doses scheduled for this calendar date. Scan or upload a prescription to set up active dose plans.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 13, height: 1.35),
                    ),
                  ],
                ),
              )
            else
              ...schedules.map((item) {
                final status = item['status'] as String;
                final isTaken = status == 'Taken';
                final timePart = (item['scheduled_time'] as String).split(' ').last;
                final time12 = AppTheme.formatTime12Hour(timePart);

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.cardDark,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.borderDark),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 72,
                        child: Text(
                          time12,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item['medicine_name'] as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${item['dosage']}  ·  ${item['meal_timing']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: isTaken ? AppTheme.emeraldMuted : AppTheme.amberMuted,
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => provider.markDoseStatus(
                            item['id'] as int,
                            item['medication_id'] as int,
                            isTaken ? 'Pending' : 'Taken',
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 40, minWidth: 82),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    isTaken ? Icons.check_circle_rounded : Icons.schedule_rounded,
                                    size: 14,
                                    color: isTaken ? AppTheme.emerald : AppTheme.amber,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    status,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isTaken ? AppTheme.emerald : AppTheme.amber,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}