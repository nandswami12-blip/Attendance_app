import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../communication/domain/communication_models.dart';
import '../data/event_repository.dart';
import '../domain/event_model.dart';

class _EventPreset {
  final String emoji;
  final String titleGu;
  final String titleEn;
  final String defaultTime;
  final String defaultVenueGu;
  final String defaultVenueEn;
  final String descGu;
  final String descEn;

  const _EventPreset({
    required this.emoji,
    required this.titleGu,
    required this.titleEn,
    required this.defaultTime,
    required this.defaultVenueGu,
    required this.defaultVenueEn,
    required this.descGu,
    required this.descEn,
  });
}

class EventFormScreen extends ConsumerStatefulWidget {
  final MandalEvent? existingEvent;

  const EventFormScreen({super.key, this.existingEvent});

  @override
  ConsumerState<EventFormScreen> createState() => _EventFormScreenState();
}

class _EventFormScreenState extends ConsumerState<EventFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _dateCtrl;
  late final TextEditingController _timeCtrl;
  late final TextEditingController _venueCtrl;
  late final TextEditingController _descCtrl;
  String _vibhag = 'A'; // 'A' | 'B' | 'BOTH' (BOTH only on create for Main Admin)
  int _repeatWeeks = 1; // 1 = once, 2 = 2 weeks, 4 = 4 weeks
  late EventStatus _status;
  late bool _notifyMembers;
  Uint8List? _pickedBannerBytes;
  bool _removeBanner = false;
  bool _isSaving = false;

  static const _presets = <_EventPreset>[
    _EventPreset(
      emoji: '🪷',
      titleGu: 'રવિસભા',
      titleEn: 'Ravi Sabha',
      defaultTime: '6:00 PM',
      defaultVenueGu: 'લોયાધામ મંદિર',
      defaultVenueEn: 'Loyadham Mandir',
      descGu: 'જય સ્વામિનારાયણ 🙏 સૌ ભક્તોને રવિસભામાં સમયસર પધારવા ભાવભર્યું આમંત્રણ.',
      descEn: 'Jay Swaminarayan 🙏 Warm invitation to attend weekly Ravi Sabha on time.',
    ),
    _EventPreset(
      emoji: '🙏',
      titleGu: 'નંદ કિશોર સભા',
      titleEn: 'Nand Kishor Sabha',
      defaultTime: '8:30 PM',
      defaultVenueGu: 'લોયાધામ સભા હોલ',
      defaultVenueEn: 'Loyadham Sabha Hall',
      descGu: 'જય સ્વામિનારાયણ 🙏 નંદ કિશોર મંડળની સાપ્તાહિક સત્સંગ સભા.',
      descEn: 'Jay Swaminarayan 🙏 Weekly Nand Kishor Mandal Satsang Sabha.',
    ),
    _EventPreset(
      emoji: '🎶',
      titleGu: 'કીર્તન સંધ્યા',
      titleEn: 'Kirtan Sandhya',
      defaultTime: '8:00 PM',
      defaultVenueGu: 'લોયાધામ મંદિર',
      defaultVenueEn: 'Loyadham Mandir',
      descGu: 'જય સ્વામિનારાયણ 🙏 ભક્તિ અને કીર્તન આરાધના સભા.',
      descEn: 'Jay Swaminarayan 🙏 Devotional Kirtan Aradhana Sabha.',
    ),
    _EventPreset(
      emoji: '🎊',
      titleGu: 'ઉત્સવ / મહોત્સવ',
      titleEn: 'Mandal Utsav',
      defaultTime: '5:00 PM',
      defaultVenueGu: 'લોયાધામ મંદિર',
      defaultVenueEn: 'Loyadham Mandir',
      descGu: 'જય સ્વામિનારાયણ 🙏 ભવ્ય મહોત્સવ અને પ્રસાદનું આયોજન.',
      descEn: 'Jay Swaminarayan 🙏 Grand Mandal Utsav & Prasad celebration.',
    ),
    _EventPreset(
      emoji: '🎂',
      titleGu: 'જન્મદિવસ સભા',
      titleEn: 'Birthday Sabha',
      defaultTime: '8:30 PM',
      defaultVenueGu: 'લોયાધામ સભા હોલ',
      defaultVenueEn: 'Loyadham Sabha Hall',
      descGu: 'જય સ્વામિનારાયણ 🙏 સત્સંગ અને શુભેચ્છા સભા.',
      descEn: 'Jay Swaminarayan 🙏 Satsang and birthday celebration.',
    ),
  ];

  static const _quickVenuesGu = <String>[
    'લોયાધામ મંદિર',
    'લોયાધામ સભા હોલ',
    'મંદિર',
    'યુવા કેન્દ્ર, સુરત',
  ];

  static const _quickVenuesEn = <String>[
    'Loyadham Mandir',
    'Loyadham Sabha Hall',
    'Mandir',
    'Yuva Kendra, Surat',
  ];

  bool get _isEditing => widget.existingEvent != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingEvent;
    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _dateCtrl = TextEditingController(
      text: existing?.date ?? DateFormat('yyyy-MM-dd').format(DateTime.now()),
    );
    _timeCtrl = TextEditingController(text: existing?.time ?? '07:00 PM');
    _venueCtrl = TextEditingController(text: existing?.venue ?? '');
    _descCtrl = TextEditingController(text: existing?.description ?? '');
    _vibhag = existing?.vibhag ?? ref.read(activeVibhagProvider);
    _status = existing?.status ?? EventStatus.planned;
    final parsedDate = existing != null ? DateTime.tryParse(existing.date) : null;
    final todayStart = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
    );
    final isPast =
        parsedDate != null && parsedDate.isBefore(todayStart);
    _notifyMembers = existing != null
        ? (existing.status == EventStatus.planned && !isPast)
        : !isPast;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _dateCtrl.dispose();
    _timeCtrl.dispose();
    _venueCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_dateCtrl.text) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() {
        _dateCtrl.text = DateFormat('yyyy-MM-dd').format(picked);
      });
    }
  }

  String _formatGujaratiDayHint(String dateStr, bool isGu) {
    final dt = DateTime.tryParse(dateStr.trim());
    if (dt == null) return '';
    if (!isGu) {
      return DateFormat('EEEE, dd MMM yyyy').format(dt);
    }
    const weekdaysGu = [
      'સોમવાર',
      'મંગળવાર',
      'બુધવાર',
      'ગુરુવાર',
      'શુક્રવાર',
      'શનિવાર',
      'રવિવાર',
    ];
    const monthsGu = [
      'જાન્યુઆરી',
      'ફેબ્રુઆરી',
      'માર્ચ',
      'એપ્રિલ',
      'મે',
      'જૂન',
      'જુલાઈ',
      'ઓગસ્ટ',
      'સપ્ટેમ્બર',
      'ઓક્ટોબર',
      'નવેમ્બર',
      'ડિસેમ્બર',
    ];
    final wd = weekdaysGu[dt.weekday - 1];
    final mo = monthsGu[dt.month - 1];
    return '$wd • ${dt.day} $mo ${dt.year}';
  }

  void _applyPreset(_EventPreset p, bool isGu) {
    setState(() {
      _nameCtrl.text = isGu ? p.titleGu : p.titleEn;
      _timeCtrl.text = p.defaultTime;
      if (_venueCtrl.text.trim().isEmpty) {
        _venueCtrl.text = isGu ? p.defaultVenueGu : p.defaultVenueEn;
      }
      if (_descCtrl.text.trim().isEmpty) {
        _descCtrl.text = isGu ? p.descGu : p.descEn;
      }
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (picked != null && mounted) {
      final h12 = picked.hourOfPeriod == 0 ? 12 : picked.hourOfPeriod;
      final mm = picked.minute.toString().padLeft(2, '0');
      final period = picked.period == DayPeriod.am ? 'AM' : 'PM';
      _timeCtrl.text = '$h12:$mm $period';
    }
  }

  Future<void> _pickBanner() async {
    final isGu = AppLocalizations.of(context)?.localeName == 'gu';
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined,
                  color: AppColors.primaryMaroon),
              title: Text(isGu ? 'ગેલેરીમાંથી ફોટો પસંદ કરો' : 'Choose from Gallery'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined,
                  color: AppColors.primaryMaroon),
              title: Text(isGu ? 'કેમેરાથી ફોટો લો' : 'Take Photo with Camera'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    final picked = await ImagePicker().pickImage(
      source: source,
      imageQuality: 84,
      maxWidth: 1600,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (mounted) {
      setState(() {
        _pickedBannerBytes = bytes;
        _removeBanner = false;
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);
    final l10n = AppLocalizations.of(context)!;
    final repo = ref.read(eventRepositoryProvider);

    try {
      if (_isEditing) {
        final existing = widget.existingEvent!;
        final scheduleChanged = existing.date != _dateCtrl.text.trim() ||
            existing.time != _timeCtrl.text.trim() ||
            existing.venue != _venueCtrl.text.trim();

        await repo.updateEvent(
          eventId: existing.id,
          name: _nameCtrl.text,
          date: _dateCtrl.text,
          time: _timeCtrl.text,
          venue: _venueCtrl.text,
          description: _descCtrl.text,
          status: _status,
          vibhag: _vibhag,
          notifyMembers: _notifyMembers,
          bannerBytes: _pickedBannerBytes,
          removeBanner: _removeBanner,
        );

        if (!mounted) return;
        if (_notifyMembers && scheduleChanged && _status == EventStatus.planned) {
          final updatedEvent = MandalEvent(
            id: existing.id,
            name: _nameCtrl.text.trim(),
            date: _dateCtrl.text.trim(),
            time: _timeCtrl.text.trim(),
            venue: _venueCtrl.text.trim(),
            description: _descCtrl.text.trim(),
            status: _status,
            attendanceStatus: existing.attendanceStatus,
            vibhag: _vibhag,
            bannerUrl: _removeBanner ? '' : existing.bannerUrl,
            createdBy: existing.createdBy,
          );
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(l10n.eventSaved),
              content: Text(l10n.templateChanged),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    context.pop();
                  },
                  child: Text(l10n.cancel),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    context.pop();
                    context.push(
                      '/events/${existing.id}/reminders',
                      extra: {
                        'event': updatedEvent,
                        'template': ReminderTemplateType.changed,
                      },
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(120, 42),
                  ),
                  child: Text(l10n.sendReminder),
                ),
              ],
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.eventSaved)),
          );
          context.pop();
        }
      } else {
        final baseDate =
            DateTime.tryParse(_dateCtrl.text.trim()) ?? DateTime.now();
        final targetVibhags = _vibhag == 'BOTH' ? ['A', 'B'] : [_vibhag];
        final isGu = l10n.localeName == 'gu';
        var createdCount = 0;

        for (var w = 0; w < _repeatWeeks; w++) {
          final occDate = baseDate.add(Duration(days: 7 * w));
          final occDateStr = DateFormat('yyyy-MM-dd').format(occDate);
          for (final v in targetVibhags) {
            await repo.createEvent(
              name: _nameCtrl.text,
              date: occDateStr,
              time: _timeCtrl.text,
              venue: _venueCtrl.text,
              description: _descCtrl.text,
              vibhag: v,
              notifyMembers: _notifyMembers && w == 0,
              bannerBytes: _pickedBannerBytes,
            );
            createdCount++;
          }
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                createdCount > 1
                    ? (isGu
                        ? '$createdCount કાર્યક્રમો સફળતાપૂર્વક બનાવાયા ✓'
                        : '$createdCount events created ✓')
                    : l10n.eventSaved,
              ),
              backgroundColor: AppColors.successGreen,
            ),
          );
          context.pop();
        }
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final isMainAdmin = ref.watch(currentAppUserProvider).valueOrNull?.isMainAdmin == true;
    final dayHint = _formatGujaratiDayHint(_dateCtrl.text, isGu);

    return Scaffold(
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
          CurvedMaroonHeader(
            title: _isEditing ? l10n.editEvent : l10n.createEvent,
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: RoyalFiligreeCard(
                glowColor: AppColors.accentGold,
                cornerLength: 14,
                padding: const EdgeInsets.all(16),
                child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!_isEditing) ...[
                          Text(
                            isGu
                                ? '૧-ટેપ ક્વિક ટેમ્પલેટ (વૈકલ્પિક)'
                                : '1-Tap Quick Templates (Optional)',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryMaroon,
                            ),
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            height: 36,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _presets.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 6),
                              itemBuilder: (_, i) {
                                final p = _presets[i];
                                return ActionChip(
                                  backgroundColor: AppColors.creamCard,
                                  side: const BorderSide(
                                      color: AppColors.goldBorder),
                                  label: Text(
                                    '${p.emoji} ${isGu ? p.titleGu : p.titleEn}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primaryMaroon,
                                    ),
                                  ),
                                  onPressed: () => _applyPreset(p, isGu),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        // Optional Event Banner Photo Picker (Upload / Replace / Remove)
                        Builder(
                          builder: (context) {
                            final hasRemote = !_removeBanner &&
                                widget.existingEvent?.displayBannerUrl != null;
                            final hasPreview =
                                _pickedBannerBytes != null || hasRemote;
                            return GestureDetector(
                              onTap: _pickBanner,
                              child: Container(
                                height: 155,
                                decoration: BoxDecoration(
                                  color: AppColors.backgroundWarm,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: AppColors.goldBright,
                                    width: 1.5,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(13),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (_pickedBannerBytes != null)
                                        Image.memory(
                                          _pickedBannerBytes!,
                                          fit: BoxFit.cover,
                                          width: double.infinity,
                                        )
                                      else if (hasRemote)
                                        Image.network(
                                          widget.existingEvent!
                                              .displayBannerUrl!,
                                          fit: BoxFit.cover,
                                          width: double.infinity,
                                        )
                                      else
                                        Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            const Icon(
                                              Icons.add_photo_alternate_outlined,
                                              size: 36,
                                              color: AppColors.primaryMaroon,
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              l10n.localeName == 'gu'
                                                  ? 'કાર્યક્રમનો બેનર ફોટો ઉમેરો (વૈકલ્પિક)'
                                                  : 'Upload Event Banner Photo (Optional)',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.primaryMaroon,
                                              ),
                                            ),
                                          ],
                                        ),
                                      if (hasPreview) ...[
                                        Positioned(
                                          top: 8,
                                          right: 8,
                                          child: CircleAvatar(
                                            radius: 16,
                                            backgroundColor: Colors.black
                                                .withValues(alpha: 0.65),
                                            child: IconButton(
                                              padding: EdgeInsets.zero,
                                              iconSize: 18,
                                              icon: const Icon(Icons.close,
                                                  color: Colors.white),
                                              tooltip: l10n.localeName == 'gu'
                                                  ? 'ફોટો દૂર કરો'
                                                  : 'Remove Photo',
                                              onPressed: () => setState(() {
                                                _pickedBannerBytes = null;
                                                _removeBanner = true;
                                              }),
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          bottom: 8,
                                          right: 8,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 5),
                                            decoration: BoxDecoration(
                                              color: Colors.black
                                                  .withValues(alpha: 0.65),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                            child: Text(
                                              l10n.localeName == 'gu'
                                                  ? '📷 ફોટો બદલો'
                                                  : '📷 Change Photo',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _nameCtrl,
                          decoration:
                              InputDecoration(labelText: l10n.eventNameLabel),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? l10n.fieldRequired
                              : null,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _dateCtrl,
                                readOnly: true,
                                onTap: _pickDate,
                                decoration: InputDecoration(
                                  labelText: l10n.eventDateLabel,
                                  suffixIcon:
                                      const Icon(Icons.calendar_today_outlined),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: TextFormField(
                                controller: _timeCtrl,
                                readOnly: true,
                                onTap: _pickTime,
                                decoration: InputDecoration(
                                  labelText: l10n.eventTimeLabel,
                                  suffixIcon:
                                      const Icon(Icons.access_time_outlined),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (dayHint.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              '📅 $dayHint',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryMaroon,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _venueCtrl,
                          decoration:
                              InputDecoration(labelText: l10n.eventVenueLabel),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? l10n.fieldRequired
                              : null,
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: (isGu ? _quickVenuesGu : _quickVenuesEn)
                              .map(
                                (v) => ActionChip(
                                  backgroundColor: AppColors.creamCard,
                                  side: const BorderSide(
                                    color: AppColors.goldBorder,
                                  ),
                                  label: Text(
                                    '📍 $v',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.primaryMaroon,
                                    ),
                                  ),
                                  onPressed: () =>
                                      setState(() => _venueCtrl.text = v),
                                ),
                              )
                              .toList(),
                        ),
                        if (isMainAdmin) ...[
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            value: _isEditing && _vibhag == 'BOTH' ? 'A' : _vibhag,
                            decoration: const InputDecoration(
                              labelText: 'વિભાગ (Vibhag)',
                              prefixIcon: Icon(Icons.account_tree_outlined),
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: 'A',
                                child: Text('વિભાગ A (Vibhag A)'),
                              ),
                              const DropdownMenuItem(
                                value: 'B',
                                child: Text('વિભાગ B (Vibhag B)'),
                              ),
                              if (!_isEditing)
                                DropdownMenuItem(
                                  value: 'BOTH',
                                  child: Text(
                                    isGu
                                        ? 'બંને વિભાગ (A + B એકસાથે)'
                                        : 'Both Vibhags (A + B Together)',
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _vibhag = v);
                            },
                          ),
                        ],
                        if (!_isEditing) ...[
                          const SizedBox(height: 12),
                          DropdownButtonFormField<int>(
                            value: _repeatWeeks,
                            decoration: InputDecoration(
                              labelText: isGu
                                  ? 'પુનરાવર્તન (સાપ્તાહિક સભા)'
                                  : 'Repeat Schedule',
                              prefixIcon: const Icon(Icons.repeat_rounded),
                            ),
                            items: [
                              DropdownMenuItem(
                                value: 1,
                                child: Text(
                                  isGu
                                      ? 'ફક્ત ૧ વખત (આ તારીખે જ)'
                                      : 'Only Once (Single Date)',
                                ),
                              ),
                              DropdownMenuItem(
                                value: 2,
                                child: Text(
                                  isGu
                                      ? 'દર અઠવાડિયે (૨ અઠવાડિયા)'
                                      : 'Weekly (Next 2 Weeks)',
                                ),
                              ),
                              DropdownMenuItem(
                                value: 4,
                                child: Text(
                                  isGu
                                      ? 'દર અઠવાડિયે (૪ અઠવાડિયા)'
                                      : 'Weekly (Next 4 Weeks)',
                                ),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _repeatWeeks = v);
                            },
                          ),
                        ],
                        if (_isEditing) ...[
                          const SizedBox(height: 12),
                          DropdownButtonFormField<EventStatus>(
                            value: _status,
                            decoration: InputDecoration(
                              labelText: l10n.localeName == 'gu'
                                  ? 'કાર્યક્રમની સ્થિતિ'
                                  : 'Event Status',
                              prefixIcon: const Icon(Icons.flag_outlined),
                            ),
                            items: [
                              DropdownMenuItem(
                                value: EventStatus.planned,
                                child: Text(l10n.statusPlanned),
                              ),
                              DropdownMenuItem(
                                value: EventStatus.completed,
                                child: Text(l10n.statusCompleted),
                              ),
                              DropdownMenuItem(
                                value: EventStatus.cancelled,
                                child: Text(l10n.statusCancelled),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _status = v);
                            },
                          ),
                        ],
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _descCtrl,
                          maxLines: 3,
                          decoration: InputDecoration(
                              labelText: l10n.eventDescriptionLabel),
                        ),
                        const SizedBox(height: 8),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _notifyMembers,
                          activeColor: AppColors.primaryMaroon,
                          title: Text(
                            _isEditing
                                ? (isGu
                                    ? 'ફેરફાર અંગે સભ્યોને નોટિફિકેશન મોકલો'
                                    : 'Notify members about this update')
                                : (isGu
                                    ? 'નવા કાર્યક્રમ અંગે સભ્યોને ચેટ + ફોન નોટિફિકેશન મોકલો'
                                    : 'Notify members via chat & push notification'),
                            style: const TextStyle(fontSize: 13.5),
                          ),
                          onChanged: (v) =>
                              setState(() => _notifyMembers = v ?? false),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton(
                          onPressed: _isSaving ? null : _save,
                          child: _isSaving
                              ? const CircularProgressIndicator(
                                  color: Colors.white)
                              : Text(l10n.save),
                        ),
                      ],
                    ),
                  ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}
