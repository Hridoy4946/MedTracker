import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../services/ai_prescription_vision_service.dart';
import '../services/ocr_service.dart';
import '../theme/app_theme.dart';

class ScanScreen extends StatefulWidget {
  final VoidCallback onSaved;
  final OcrService? ocrService;
  final AiPrescriptionVisionService? aiVisionService;
  final Future<String?> Function(ImageSource source)? imagePathProvider;

  const ScanScreen({
    super.key,
    required this.onSaved,
    this.ocrService,
    this.aiVisionService,
    this.imagePathProvider,
  });

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _MedicationFormEntry {
  final TextEditingController nameController;
  final TextEditingController dosageController;
  final TextEditingController frequencyController;
  final TextEditingController timeController;
  final TextEditingController pillsController;
  final TextEditingController durationController;
  String mealTiming;

  _MedicationFormEntry({
    required String medicineName,
    required String dosage,
    required String frequency,
    required String reminderTime,
    required int initialPills,
    required int durationDays,
    required String mealTiming,
  })  : nameController = TextEditingController(text: medicineName),
        dosageController = TextEditingController(text: dosage),
        frequencyController = TextEditingController(text: frequency),
        timeController = TextEditingController(
          text: AppTheme.formatTime12Hour(reminderTime),
        ),
        pillsController = TextEditingController(text: initialPills.toString()),
        durationController = TextEditingController(text: durationDays.toString()),
        mealTiming = const ['Before Meal', 'After Meal', 'With Water'].contains(mealTiming)
            ? mealTiming
            : 'After Meal';

  factory _MedicationFormEntry.fromParsed(ParsedMedicationItem item) {
    return _MedicationFormEntry(
      medicineName: item.medicineName,
      dosage: item.dosage,
      frequency: item.frequency,
      reminderTime: item.reminderTime,
      initialPills: item.initialPills,
      durationDays: item.durationDays,
      mealTiming: item.mealTiming,
    );
  }

  factory _MedicationFormEntry.blankManual() {
    return _MedicationFormEntry(
      medicineName: '',
      dosage: '',
      frequency: 'Once Daily',
      reminderTime: '20:00',
      initialPills: 14,
      durationDays: 7,
      mealTiming: 'After Meal',
    );
  }

  ParsedMedicationItem toParsedMedicationItem() {
    final pills = int.tryParse(pillsController.text.trim()) ?? 20;
    final duration = int.tryParse(durationController.text.trim()) ?? 7;
    return ParsedMedicationItem(
      medicineName: nameController.text.trim(),
      dosage: dosageController.text.trim().isEmpty
          ? 'As prescribed'
          : dosageController.text.trim(),
      frequency: frequencyController.text.trim().isEmpty
          ? 'Once Daily'
          : frequencyController.text.trim(),
      mealTiming: mealTiming,
      durationDays: duration > 0 ? duration : 7,
      initialPills: pills > 0 ? pills : 20,
      reminderTime: AppTheme.normalizeTimeTo24Hour(timeController.text),
    );
  }

  void dispose() {
    nameController.dispose();
    dosageController.dispose();
    frequencyController.dispose();
    timeController.dispose();
    pillsController.dispose();
    durationController.dispose();
  }
}

class _ScanScreenState extends State<ScanScreen> {
  final ImagePicker _picker = ImagePicker();
  late final OcrService _ocrService;
  late final AiPrescriptionVisionService _aiVisionService;
  late final bool _ownsOcrService;

  String? _imagePath;
  String _rawText = '';
  bool _scanning = false;
  bool _scanningAi = false;
  bool _isLowClarity = false;

  final List<_MedicationFormEntry> _entries = [];

  @override
  void initState() {
    super.initState();
    _ocrService = widget.ocrService ?? OcrService();
    _aiVisionService = widget.aiVisionService ?? AiPrescriptionVisionService();
    _ownsOcrService = widget.ocrService == null;
    _entries.add(
      _MedicationFormEntry.fromParsed(
        ParsedMedicationItem(
          medicineName: 'Ibuprofen',
          dosage: '400 mg',
          frequency: 'Twice Daily',
          mealTiming: 'After Meal',
          durationDays: 7,
          initialPills: 20,
          reminderTime: '20:00',
        ),
      ),
    );
  }

  @override
  void dispose() {
    for (final entry in _entries) {
      entry.dispose();
    }
    if (_ownsOcrService) {
      _ocrService.dispose();
    }
    super.dispose();
  }

  void _replaceEntries(List<ParsedMedicationItem> items) {
    for (final entry in _entries) {
      entry.dispose();
    }
    _entries
      ..clear()
      ..addAll(items.map(_MedicationFormEntry.fromParsed));
    if (_entries.isEmpty) {
      _entries.add(_MedicationFormEntry.blankManual());
    }
  }

  void _showUnclearHandwritingPopup() {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppTheme.amberMuted,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppTheme.amber),
        ),
        content: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: AppTheme.amber),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Handwritten prescription is unclear. Use AI Vision or edit medicines manually.',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                messenger.hideCurrentSnackBar();
                _runAiVisionFallback();
              },
              child: const Text(
                'Scan with AI',
                style: TextStyle(color: AppTheme.amber, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndScan(ImageSource source) async {
    String? targetPath;
    if (widget.imagePathProvider != null) {
      targetPath = await widget.imagePathProvider!(source);
      if (targetPath == null || !mounted) return;
    } else {
      final picked = await _picker.pickImage(source: source, imageQuality: 85);
      if (picked == null || !mounted) return;

      CroppedFile? cropped;
      try {
        cropped = await ImageCropper().cropImage(
          sourcePath: picked.path,
          uiSettings: [
            AndroidUiSettings(
              toolbarTitle: 'Crop Prescription Lines',
              toolbarColor: AppTheme.cardDark,
              toolbarWidgetColor: AppTheme.emerald,
              activeControlsWidgetColor: AppTheme.emerald,
              initAspectRatio: CropAspectRatioPreset.original,
              lockAspectRatio: false,
            ),
          ],
        );
      } catch (_) {
        cropped = null;
      }

      targetPath = cropped != null ? cropped.path : picked.path;
      if (!mounted) return;
    }

    setState(() {
      _imagePath = targetPath;
      _scanning = true;
    });

    try {
      final parsed = await _ocrService.scanPrescription(targetPath);
      if (!mounted) return;
      final isGenericFallback = parsed.isLowClarity &&
          parsed.medications.length == 1 &&
          parsed.medications.first.medicineName == 'Ibuprofen' &&
          !parsed.rawText.toLowerCase().contains('ibuprofen');
      setState(() {
        _rawText = parsed.rawText;
        _isLowClarity = parsed.isLowClarity;
        _scanning = false;
        if (isGenericFallback) {
          for (final entry in _entries) {
            entry.dispose();
          }
          _entries
            ..clear()
            ..add(_MedicationFormEntry.blankManual());
        } else {
          _replaceEntries(parsed.medications);
        }
      });
      if (parsed.isLowClarity) {
        _showUnclearHandwritingPopup();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _isLowClarity = true;
      });
      _showUnclearHandwritingPopup();
    }
  }

  Future<void> _runAiVisionFallback() async {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();

    if (_imagePath == null && widget.imagePathProvider == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Please capture or select an image first.')),
      );
      return;
    }

    final targetPath = _imagePath ?? 'fallback_image.jpg';
    setState(() => _scanningAi = true);

    try {
      final parsed = await _aiVisionService.recognizePrescriptionWithAi(
        imagePath: targetPath,
        rawOcrTextHint: _rawText,
      );

      if (!mounted) return;
      setState(() {
        _rawText = parsed.rawText;
        _isLowClarity = false;
        _scanningAi = false;
        _replaceEntries(parsed.medications);
      });

      String successMsg;
      if (parsed.rawText.contains('Gemini AI Vision')) {
        successMsg = 'Prescription extracted with Gemini AI Vision! Review details below.';
      } else if (parsed.rawText.contains('API key unconfigured') ||
                 parsed.rawText.contains('HTTP 400') ||
                 parsed.rawText.contains('HTTP 401') ||
                 parsed.rawText.contains('HTTP 403') ||
                 parsed.rawText.contains('HTTP 429')) {
        successMsg = 'Gemini API Key missing/invalid (--dart-define=GEMINI_API_KEY=...). Switched to Vision + RAG fallback.';
      } else {
        successMsg = 'Prescription analyzed via Vision & RAG fallback! Review details below.';
      }

      messenger.showSnackBar(
        SnackBar(content: Text(successMsg)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _scanningAi = false);
      messenger.showSnackBar(
        const SnackBar(content: Text('AI Vision processing unavailable. Please edit medicines manually.')),
      );
    }
  }

  void _addNewMedication() {
    setState(() {
      _entries.add(_MedicationFormEntry.blankManual());
    });
  }

  void _removeMedication(int index) {
    setState(() {
      final removed = _entries.removeAt(index);
      removed.dispose();
      if (_entries.isEmpty) {
        _entries.add(_MedicationFormEntry.blankManual());
      }
    });
  }

  Future<void> _pickReminderTime(_MedicationFormEntry entry) async {
    final current24 = AppTheme.normalizeTimeTo24Hour(entry.timeController.text);
    final parts = current24.split(':');
    final initialTime = TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 20,
      minute: int.tryParse(parts[1]) ?? 0,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );
    if (picked != null && mounted) {
      final hh = picked.hour.toString().padLeft(2, '0');
      final mm = picked.minute.toString().padLeft(2, '0');
      setState(() {
        entry.timeController.text = AppTheme.formatTime12Hour('$hh:$mm');
      });
    }
  }

  Future<void> _saveAllMedications() async {
    if (_entries.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least one medication.')),
      );
      return;
    }

    for (int i = 0; i < _entries.length; i++) {
      if (_entries[i].nameController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Please enter a medicine name for Medication #${i + 1}.')),
        );
        return;
      }
    }

    final items = _entries.map((e) => e.toParsedMedicationItem()).toList();

    await context.read<AppProvider>().addScannedMedications(
      imagePath: _imagePath ?? 'manual_entry',
      rawText: _rawText.isEmpty ? 'Manual Prescription Entry' : _rawText,
      items: items,
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('All medications added to schedule & reminders set!')),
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
              'Turn single or multi-drug prescriptions into a daily plan.',
              style: TextStyle(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.cardDark,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: _isLowClarity
                      ? AppTheme.amber.withValues(alpha: 0.6)
                      : AppTheme.emerald.withValues(alpha: 0.5),
                ),
              ),
              child: Column(
                children: [
                  Text(
                    _isLowClarity ? '⚠️ LOW CLARITY / MANUAL EDIT' : '✦ AI-POWERED MULTI-DRUG OCR & CROP',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _isLowClarity ? AppTheme.amber : AppTheme.emerald,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Icon(
                    (_scanning || _scanningAi) ? Icons.hourglass_top_rounded : Icons.document_scanner_outlined,
                    size: 46,
                    color: _isLowClarity ? AppTheme.amber : AppTheme.emerald,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    (_scanning || _scanningAi)
                        ? (_scanningAi ? 'Extracting prescription using AI Vision...' : 'Recognizing multi-drug prescription text...')
                        : (_imagePath == null
                            ? 'Capture or select image — crop to prescription block'
                            : (_isLowClarity
                                ? 'Handwriting unclear — run AI Vision or edit medicines below'
                                : 'Prescription parsed — review all medications below')),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                  ),
                  if (_isLowClarity) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.amber,
                              foregroundColor: const Color(0xFF261800),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: _scanningAi ? null : _runAiVisionFallback,
                            icon: _scanningAi
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF261800)),
                                  )
                                : const Icon(Icons.auto_awesome_rounded, size: 16),
                            label: const Text(
                              'Scan with AI Vision',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: AppTheme.amber),
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: _addNewMedication,
                            icon: const Icon(Icons.edit_note_rounded, color: AppTheme.amber, size: 16),
                            label: const Text(
                              'Add Manually',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: AppTheme.amber, fontWeight: FontWeight.w600, fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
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
                onPressed: (_scanning || _scanningAi) ? null : () => _pickAndScan(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Capture & Crop Photo', style: TextStyle(fontWeight: FontWeight.w700)),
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
                onPressed: (_scanning || _scanningAi) ? null : () => _pickAndScan(ImageSource.gallery),
                icon: const Icon(Icons.upload_outlined, color: AppTheme.textPrimary),
                label: const Text(
                  'Upload & Crop from Gallery',
                  style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Parsed Medications (${_entries.length})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton.icon(
                  onPressed: _addNewMedication,
                  icon: const Icon(Icons.add, size: 16, color: AppTheme.emerald),
                  label: const Text('Add Drug', style: TextStyle(color: AppTheme.emerald)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ..._entries.asMap().entries.map((entryItem) {
              final idx = entryItem.key;
              final entry = entryItem.value;

              return Container(
                key: ObjectKey(entry),
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.cardDark,
                  borderRadius: BorderRadius.circular(16),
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
                            'Medication #${idx + 1}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.emerald),
                          ),
                        ),
                        if (_entries.length > 1)
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                            onPressed: () => _removeMedication(idx),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: entry.nameController,
                      decoration: const InputDecoration(
                        labelText: 'Medicine name',
                        hintText: 'e.g. Paracetamol',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: entry.dosageController,
                            decoration: const InputDecoration(
                              labelText: 'Dosage (e.g. 500 mg)',
                              hintText: '500 mg',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: entry.frequencyController,
                            decoration: const InputDecoration(
                              labelText: 'Frequency',
                              hintText: 'Twice Daily',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: entry.timeController,
                            decoration: InputDecoration(
                              labelText: 'Reminder Time',
                              helperText: 'e.g. 8:00 PM',
                              suffixIcon: IconButton(
                                tooltip: 'Pick time',
                                icon: const Icon(Icons.access_time_rounded, size: 18, color: AppTheme.emerald),
                                onPressed: () => _pickReminderTime(entry),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: entry.pillsController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Initial pills',
                              helperText: 'Stock count',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String>(
                            initialValue: entry.mealTiming,
                            decoration: const InputDecoration(labelText: 'Meal timing'),
                            items: const [
                              DropdownMenuItem(value: 'Before Meal', child: Text('Before Meal')),
                              DropdownMenuItem(value: 'After Meal', child: Text('After Meal')),
                              DropdownMenuItem(value: 'With Water', child: Text('With Water')),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  entry.mealTiming = val;
                                });
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: entry.durationController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Days'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 10),
            SizedBox(
              height: 50,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.emerald,
                  foregroundColor: const Color(0xFF062117),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _saveAllMedications,
                child: Text(
                  'Save ${_entries.length} ${_entries.length == 1 ? 'medication' : 'medications'} to schedule & stock',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}