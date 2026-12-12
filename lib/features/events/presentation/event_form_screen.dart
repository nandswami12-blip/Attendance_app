import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/widgets/app_ui.dart';
import '../../communication/domain/communication_models.dart';
import '../data/event_repository.dart';
import '../domain/event_model.dart';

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
  bool _isSaving = false;

  bool get _isEditing => widget.existingEvent != null;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existingEvent?.name ?? '');
    _dateCtrl = TextEditingController(
      text: widget.existingEvent?.date ??
          DateFormat('yyyy-MM-dd').format(DateTime.now()),
    );
    _timeCtrl =
        TextEditingController(text: widget.existingEvent?.time ?? '07:00 PM');
    _venueCtrl = TextEditingController(text: widget.existingEvent?.venue ?? '');
    _descCtrl =
        TextEditingController(text: widget.existingEvent?.description ?? '');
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
      _dateCtrl.text = DateFormat('yyyy-MM-dd').format(picked);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (picked != null && mounted) {
      _timeCtrl.text = picked.format(context);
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
          status: existing.status,
        );

        if (!mounted) return;
        if (scheduleChanged) {
          final updatedEvent = MandalEvent(
            id: existing.id,
            name: _nameCtrl.text.trim(),
            date: _dateCtrl.text.trim(),
            time: _timeCtrl.text.trim(),
            venue: _venueCtrl.text.trim(),
            description: _descCtrl.text.trim(),
            status: existing.status,
            attendanceStatus: existing.attendanceStatus,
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
        await repo.createEvent(
          name: _nameCtrl.text,
          date: _dateCtrl.text,
          time: _timeCtrl.text,
          venue: _venueCtrl.text,
          description: _descCtrl.text,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.eventSaved)),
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

    return Scaffold(
      body: Column(
        children: [
          CurvedMaroonHeader(
            title: _isEditing ? l10n.editEvent : l10n.createEvent,
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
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
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _venueCtrl,
                          decoration:
                              InputDecoration(labelText: l10n.eventVenueLabel),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? l10n.fieldRequired
                              : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _descCtrl,
                          maxLines: 3,
                          decoration: InputDecoration(
                              labelText: l10n.eventDescriptionLabel),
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
          ),
        ],
      ),
    );
  }
}
