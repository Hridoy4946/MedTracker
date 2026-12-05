import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../services/ocr_service.dart';
import '../theme/app_theme.dart';

class ScanScreen extends StatefulWidget {
  final VoidCallback onSaved;

  const ScanScreen({super.key, required this.onSaved});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final ImagePicker _picker = ImagePicker();
  final OcrService _ocrService = OcrService();

  String? _imagePath;
  String _rawText = '';
  bool _scanning = false;

  final _medicineCtrl = TextEditingController(text: 'Ibuprofen');
  final _dosageCtrl = TextEditingController(text: '400 mg');
  final _frequencyCtrl = TextEditingController(text: 'Twice Daily');
  final _timeCtrl = TextEditingController(text: '20:00');
  final _durationCtrl = TextEditingController(text: '7');
  final _pillsCtrl = TextEditingController(text: '20');
  String _mealTiming = 'After Meal';

  @override
  void dispose() {
    _ocrService.dispose();
    _medicineCtrl.dispose();
    _dosageCtrl.dispose();
    _frequencyCtrl.dispose();
    _timeCtrl.dispose();
    _durationCtrl.dispose();
    _pillsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndScan(ImageSource source) async {
    final picked = await _picker.pickImage(source: source, imageQuality: 85);
    if (picked == null) return;

    setState(() {
      _imagePath = picked.path;
      _scanning = true;
    });

    try {
      final parsed = await _ocrService.scanPrescription(picked.path);
      if (!mounted) return;
      setState(() {
        _rawText = parsed.rawText;
        if (parsed.medicineName.isNotEmpty) _medicineCtrl.text = parsed.medicineName;
        if (parsed.dosage.isNotEmpty) _dosageCtrl.text = parsed.dosage;
        if (parsed.frequency.isNotEmpty) _frequencyCtrl.text = parsed.frequency;
        _mealTiming = parsed.mealTiming;
        _scanning = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _scanning = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not read text automatically—edit fields manually.')),
      );
    }
  }

  Future<void> _saveMedication() async {
    final name = _medicineCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a medicine name.')),
      );
      return;
    }

    await context.read<AppProvider>().addScannedMedication(
      imagePath: _imagePath ?? 'manual_entry',
      rawText: _rawText.isEmpty ? '$name ${_dosageCtrl.text.trim()}' : _rawText,
      medicineName: name,
      dosage: _dosageCtrl.text.trim().isEmpty ? '500 mg' : _dosageCtrl.text.trim(),
      frequency: _frequencyCtrl.text.trim().isEmpty ? 'Once Daily' : _frequencyCtrl.text.trim(),
      mealTiming: _mealTiming,
      reminderTime: _timeCtrl.text.trim().isEmpty ? '20:00' : _timeCtrl.text.trim(),
      durationDays: int.tryParse(_durationCtrl.text.trim()) ?? 7,
      initialPills: int.tryParse(_pillsCtrl.text.trim()) ?? 15,
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Medication added to schedule & reminder set!')),
    );
    widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Scan prescription',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'Turn your prescription into a daily plan.',
              style: TextStyle(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.cardDark,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppTheme.emerald.withValues(alpha: 0.5)),
              ),
              child: Column(
                children: [
                  const Text(
                    '✦ AI-POWERED OCR',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.emerald,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Icon(
                    _scanning ? Icons.hourglass_top_rounded : Icons.document_scanner_outlined,
                    size: 46,
                    color: AppTheme.emerald,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _scanning
                        ? 'Recognizing prescription text...'
                        : (_imagePath == null
                        ? 'Keep all four corners clear in frame or gallery image'
                        : 'Scanned image ready — verify details below'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                  ),
                  if (_rawText.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.bgDark,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _rawText,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.emerald,
                  foregroundColor: const Color(0xFF062117),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => _pickAndScan(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Capture Photo', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppTheme.borderDark),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => _pickAndScan(ImageSource.gallery),
                icon: const Icon(Icons.upload_outlined, color: AppTheme.textPrimary),
                label: const Text(
                  'Upload from Gallery',
                  style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'Verify & confirm medication',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _medicineCtrl,
              decoration: const InputDecoration(labelText: 'Medicine name'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _dosageCtrl,
                    decoration: const InputDecoration(labelText: 'Dosage (e.g. 500 mg)'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _frequencyCtrl,
                    decoration: const InputDecoration(labelText: 'Frequency'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _timeCtrl,
                    decoration: const InputDecoration(labelText: 'Reminder (HH:mm)'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _pillsCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Initial pills'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _mealTiming,
              decoration: const InputDecoration(labelText: 'Meal timing'),
              items: const [
                DropdownMenuItem(value: 'Before Meal', child: Text('Before Meal')),
                DropdownMenuItem(value: 'After Meal', child: Text('After Meal')),
                DropdownMenuItem(value: 'With Water', child: Text('With Water')),
              ],
              onChanged: (val) {
                if (val != null) setState(() => _mealTiming = val);
              },
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 50,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.emerald,
                  foregroundColor: const Color(0xFF062117),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _saveMedication,
                child: const Text(
                  'Save to Schedule & Inventory',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}