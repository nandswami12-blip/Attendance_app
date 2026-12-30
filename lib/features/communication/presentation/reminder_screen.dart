import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/l10n/locale_controller.dart';
import '../../../core/widgets/app_ui.dart';
import '../../events/domain/event_model.dart';
import '../../members/data/member_repository.dart';
import '../../members/domain/member_model.dart';
import '../data/communication_repository.dart';
import '../domain/communication_models.dart';

class ReminderScreen extends ConsumerStatefulWidget {
  final MandalEvent event;
  final ReminderTemplateType initialTemplate;

  const ReminderScreen({
    super.key,
    required this.event,
    this.initialTemplate = ReminderTemplateType.reminder,
  });

  @override
  ConsumerState<ReminderScreen> createState() => _ReminderScreenState();
}

class _ReminderScreenState extends ConsumerState<ReminderScreen> {
  late ReminderTemplateType _template;
  late final TextEditingController _messageCtrl;
  final Set<String> _selectedMemberIds = {};
  final Set<String> _openedMemberIds = {};
  bool _audienceInitialized = false;
  String _lastLangCode = 'en';

  @override
  void initState() {
    super.initState();
    _template = widget.initialTemplate;
    _messageCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _messageCtrl.dispose();
    super.dispose();
  }

  void _refreshMessageTemplate(String langCode) {
    _lastLangCode = langCode;
    _messageCtrl.text = _template.buildMessage(
      event: widget.event,
      memberName: '{Name}',
      languageCode: langCode,
    );
  }

  String _templateLabel(AppLocalizations l10n, ReminderTemplateType t) {
    switch (t) {
      case ReminderTemplateType.newEvent:
        return l10n.templateNewEvent;
      case ReminderTemplateType.reminder:
        return l10n.templateReminder;
      case ReminderTemplateType.absent:
        return l10n.templateAbsent;
      case ReminderTemplateType.changed:
        return l10n.templateChanged;
      case ReminderTemplateType.cancelled:
        return l10n.templateCancelled;
    }
  }

  Future<void> _openWhatsAppDirect(
    List<Member> selectedMembers,
    AppLocalizations l10n,
  ) async {
    final commRepo = ref.read(communicationRepositoryProvider);
    int opened = 0;

    for (final m in selectedMembers) {
      final personalized =
          _messageCtrl.text.replaceAll('{Name}', m.fullName);
      final didOpen = await commRepo.openWhatsAppForMember(
        mobileNumber: m.mobileNumber,
        message: personalized,
      );
      if (didOpen) {
        opened++;
        setState(() => _openedMemberIds.add(m.id));
      }
    }

    await commRepo.logReminderAttempt(
      eventId: widget.event.id,
      templateType: _template,
      targetCount: selectedMembers.length,
      openedCount: opened,
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${l10n.statusWhatsappOpened}: $opened / ${selectedMembers.length}. ${l10n.whatsappManualNote}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final langCode = ref.watch(localeControllerProvider).languageCode;
    if (_messageCtrl.text.isEmpty || _lastLangCode != langCode) {
      _refreshMessageTemplate(langCode);
    }

    final membersAsync = ref.watch(membersStreamProvider);
    final consents = ref.watch(allConsentsStreamProvider).valueOrNull ?? {};

    return Scaffold(
      body: Column(
        children: [
          CurvedMaroonHeader(
            title: l10n.sendReminder,
            subtitle: widget.event.name,
          ),
          Expanded(
            child: membersAsync.when(
              data: (allMembers) {
                final activeMembers =
                    allMembers.where((m) => m.isActive).toList();

                if (!_audienceInitialized) {
                  _selectedMemberIds.addAll(activeMembers.map((m) => m.id));
                  _audienceInitialized = true;
                }

                final selectedList = activeMembers
                    .where((m) => _selectedMemberIds.contains(m.id))
                    .toList();
                final allSelected = activeMembers.isNotEmpty &&
                    selectedList.length == activeMembers.length;

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    DropdownButtonFormField<ReminderTemplateType>(
                      value: _template,
                      decoration:
                          InputDecoration(labelText: l10n.selectTemplate),
                      items: ReminderTemplateType.values
                          .map(
                            (t) => DropdownMenuItem(
                              value: t,
                              child: Text(_templateLabel(l10n, t)),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setState(() {
                            _template = v;
                            _refreshMessageTemplate(langCode);
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                    Text(
                      l10n.messagePreview,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    // WhatsApp-styled editable preview bubble
                    Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFFE7FFDB),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.successGreen.withValues(alpha: 0.4),
                        ),
                      ),
                      padding: const EdgeInsets.all(10),
                      child: TextField(
                        controller: _messageCtrl,
                        maxLines: 5,
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${l10n.reminderAudience} (${selectedList.length}/${activeMembers.length})',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              if (allSelected) {
                                _selectedMemberIds.clear();
                              } else {
                                _selectedMemberIds.addAll(
                                    activeMembers.map((m) => m.id));
                              }
                            });
                          },
                          child: Text(allSelected ? 'Clear All' : 'Select All'),
                        ),
                      ],
                    ),
                    if (activeMembers.isEmpty)
                      EmptyStateView(
                        icon: Icons.people_outline,
                        message: l10n.noMembersFound,
                      )
                    else
                      ...activeMembers.map((m) {
                        final checked = _selectedMemberIds.contains(m.id);
                        final opened = _openedMemberIds.contains(m.id);
                        final hasConsent =
                            consents[m.id]?.hasConsented ?? false;
                        return Card(
                          margin: const EdgeInsets.only(bottom: 6),
                          child: CheckboxListTile(
                            value: checked,
                            onChanged: (val) {
                              setState(() {
                                if (val == true) {
                                  _selectedMemberIds.add(m.id);
                                } else {
                                  _selectedMemberIds.remove(m.id);
                                }
                              });
                            },
                            title: Row(
                              children: [
                                Expanded(
                                  child: TranslatedText(
                                    m.fullName,
                                    isPersonName: true,
                                    prefix: '${m.memberNumber}. ',
                                  ),
                                ),
                                if (hasConsent)
                                  const Icon(Icons.verified,
                                      size: 15, color: AppColors.successGreen),
                              ],
                            ),
                            subtitle: Text(
                              opened
                                  ? '${m.mobileNumber} • ${l10n.statusWhatsappOpened}'
                                  : m.mobileNumber,
                            ),
                          ),
                        );
                      }),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: selectedList.isEmpty
                          ? null
                          : () => _openWhatsAppDirect(selectedList, l10n),
                      icon: const Icon(Icons.chat),
                      label: Text('${l10n.openWhatsapp} (${selectedList.length})'),
                    ),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => EmptyStateView(
                icon: Icons.error_outline,
                message: 'Error: $e',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
