import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/widgets/app_ui.dart';
import '../../attendance/data/attendance_repository.dart';
import '../../attendance/domain/attendance_model.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../chat/data/chat_repository.dart';
import '../../communication/domain/communication_models.dart';
import '../data/event_repository.dart';
import '../domain/event_model.dart';

class EventDetailsScreen extends ConsumerWidget {
  final MandalEvent event;

  const EventDetailsScreen({super.key, required this.event});

  Future<void> _uploadEventPhotos(
    BuildContext context,
    AppLocalizations l10n,
    MandalEvent liveEvent,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final picker = ImagePicker();
    final xFiles = await picker.pickMultiImage(
      maxWidth: 1400,
      imageQuality: 85,
    );
    if (xFiles.isEmpty || !context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isGu
              ? '${xFiles.length} ફોટા અપલોડ થઈ રહ્યા છે...'
              : 'Uploading ${xFiles.length} photo(s)...',
        ),
      ),
    );

    try {
      final client = Supabase.instance.client;
      var count = 0;
      String? firstPhotoUrl;
      for (final xFile in xFiles) {
        final bytes = await xFile.readAsBytes();
        final ts = DateTime.now().microsecondsSinceEpoch;
        final path = 'gallery/events/${liveEvent.id}/photo_$ts.jpg';
        await client.storage.from('member-photos').uploadBinary(
              path,
              bytes,
              fileOptions:
                  const FileOptions(upsert: true, contentType: 'image/jpeg'),
            );
        final url = client.storage.from('member-photos').getPublicUrl(path);
        firstPhotoUrl ??= url;
        await client.from('gallery_photos').insert({
          'title': xFiles.length > 1
              ? '${liveEvent.name} (${count + 1})'
              : liveEvent.name,
          'category': 'events',
          'event_id': liveEvent.id,
          'image_url': url,
          'created_by': client.auth.currentUser?.id,
        });
        count++;
      }
      if (count > 0) {
        await ChatRepository(client).announceMediaUpload(
          mediaKind: 'gallery',
          title: count > 1
              ? '${liveEvent.name} ($count ફોટા)'
              : liveEvent.name,
          eventId: liveEvent.id,
          imageUrl: firstPhotoUrl,
        );
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isGu
                  ? '$count ફોટો અપલોડ થયા!'
                  : '$count photo(s) uploaded!',
            ),
            backgroundColor: AppColors.successGreen,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Upload failed: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _downloadEventPhoto(
    BuildContext context,
    String url,
    String title,
  ) async {
    final isGu = AppLocalizations.of(context)?.localeName == 'gu';
    try {
      final res =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      final safeName = title
          .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final fileName =
          '${safeName.isEmpty ? 'event_photo' : safeName}_${DateTime.now().millisecondsSinceEpoch}.jpg';

      File? savedFile;
      if (!kIsWeb && Platform.isAndroid) {
        try {
          final dlDir =
              Directory('/storage/emulated/0/Download/NandKishorMandal');
          if (!await dlDir.exists()) await dlDir.create(recursive: true);
          final candidate = File('${dlDir.path}/$fileName');
          await candidate.writeAsBytes(res.bodyBytes);
          savedFile = candidate;
        } catch (_) {
          final extDir = await getExternalStorageDirectory();
          if (extDir != null) {
            final candidate = File('${extDir.path}/$fileName');
            await candidate.writeAsBytes(res.bodyBytes);
            savedFile = candidate;
          }
        }
      }
      if (savedFile == null) {
        final docsDir = await getApplicationDocumentsDirectory();
        final candidate = File('${docsDir.path}/$fileName');
        await candidate.writeAsBytes(res.bodyBytes);
        savedFile = candidate;
      }

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isGu
                ? 'ફોટો ડાઉનલોડ થયો: $fileName'
                : 'Photo downloaded: $fileName',
          ),
          backgroundColor: AppColors.successGreen,
          action: SnackBarAction(
            label: isGu ? 'શેર કરો' : 'Share',
            textColor: Colors.white,
            onPressed: () {
              Share.shareXFiles([XFile(savedFile!.path)], text: title);
            },
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isGu ? 'ડાઉનલોડ નિષ્ફળ: $e' : 'Download failed: $e'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  Future<void> _renameEventPhoto(
    BuildContext context,
    String photoId,
    String currentTitle,
  ) async {
    final isGu = AppLocalizations.of(context)?.localeName == 'gu';
    final ctrl = TextEditingController(text: currentTitle);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isGu ? 'ફોટોનું નામ બદલો' : 'Edit Photo Title'),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(
            labelText: isGu ? 'ફોટોનું નામ / શીર્ષક' : 'Photo Title',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isGu ? 'રદ કરો' : 'Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(90, 40)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isGu ? 'સાચવો' : 'Save'),
          ),
        ],
      ),
    );
    if (saved != true || ctrl.text.trim().isEmpty) return;
    try {
      await Supabase.instance.client.rpc('rename_gallery_photo', params: {
        'p_photo_id': photoId,
        'p_title': ctrl.text.trim(),
      });
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isGu ? 'ફોટોનું નામ બદલાયું!' : 'Photo title updated!'),
            backgroundColor: AppColors.successGreen,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: AppColors.errorRed),
        );
      }
    }
  }

  Future<void> _deleteEventPhoto(
    BuildContext context,
    String photoId,
  ) async {
    final isGu = AppLocalizations.of(context)?.localeName == 'gu';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isGu ? 'ફોટો ડિલીટ કરો?' : 'Delete Photo?'),
        content: Text(
          isGu
              ? 'આ ફોટો કાર્યક્રમ ગેલેરીમાંથી દૂર થઈ જશે.'
              : 'This photo will be removed from event gallery.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isGu ? 'રદ કરો' : 'Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.errorRed,
              minimumSize: const Size(90, 40),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isGu ? 'ડિલીટ' : 'Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Supabase.instance.client.rpc('delete_event_gallery_photo', params: {
        'p_photo_id': photoId,
      });
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isGu ? 'ફોટો ડિલીટ થયો' : 'Photo deleted'),
            backgroundColor: AppColors.successGreen,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: AppColors.errorRed),
        );
      }
    }
  }

  void _openEventPhoto(
    BuildContext context,
    String url,
    String title, {
    String? photoId,
    bool canManage = false,
  }) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(child: Image.network(url, fit: BoxFit.contain)),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (canManage && photoId != null && photoId.isNotEmpty) ...[
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, color: Colors.white),
                      onPressed: () =>
                          _renameEventPhoto(context, photoId, title),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.delete_outline,
                        color: Colors.redAccent,
                      ),
                      onPressed: () => _deleteEventPhoto(ctx, photoId),
                    ),
                  ],
                  IconButton(
                    icon: const Icon(
                      Icons.download_rounded,
                      color: AppColors.goldLight,
                    ),
                    onPressed: () => _downloadEventPhoto(context, url, title),
                  ),
                  IconButton(
                    icon: const Icon(Icons.share, color: Colors.white),
                    onPressed: () async {
                      try {
                        final res = await http
                            .get(Uri.parse(url))
                            .timeout(const Duration(seconds: 20));
                        final tmp = await getTemporaryDirectory();
                        final f = File(
                          '${tmp.path}/share_${DateTime.now().millisecondsSinceEpoch}.jpg',
                        );
                        await f.writeAsBytes(res.bodyBytes);
                        await Share.shareXFiles([XFile(f.path)], text: title);
                      } catch (_) {
                        await Share.share('$title\n$url');
                      }
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 28),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmCancel(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    MandalEvent liveEvent,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.cancelEvent),
        content: Text(l10n.confirmCancelEvent),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.errorRed,
              minimumSize: const Size(100, 42),
            ),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(eventRepositoryProvider).updateEvent(
            eventId: liveEvent.id,
            name: liveEvent.name,
            date: liveEvent.date,
            time: liveEvent.time,
            venue: liveEvent.venue,
            description: liveEvent.description,
            status: EventStatus.cancelled,
          );
    }
  }

  Future<void> _confirmPermanentDelete(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    MandalEvent event,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isGu ? 'કાર્યક્રમ નિષ્ક્રિય / રદ કરો?' : 'Archive / Cancel Event?',
        ),
        content: Text(
          isGu
              ? '"${event.name}" કાર્યક્રમને નિષ્ક્રિય (રદ) કરવામાં આવશે. તેની પાછલી બધી હાજરી અને ફોટા સુરક્ષિત રહેશે અને તે "રદ" વિભાગમાં દેખાશે.'
              : '"${event.name}" will be marked cancelled/archived. All past attendance and photos will remain safely preserved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.warningOrange,
              minimumSize: const Size(110, 42),
            ),
            child: Text(isGu ? 'નિષ્ક્રિય કરો' : 'Archive'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      try {
        await ref.read(eventRepositoryProvider).updateEvent(
              eventId: event.id,
              name: event.name,
              date: event.date,
              time: event.time,
              venue: event.venue,
              description: event.description,
              status: EventStatus.cancelled,
              vibhag: event.vibhag,
              notifyMembers: false,
            );
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isGu
                  ? '"${event.name}" કાર્યક્રમ નિષ્ક્રિય થયો (જૂની હાજરી સુરક્ષિત છે).'
                  : '"${event.name}" archived (old attendance preserved).',
            ),
            backgroundColor: AppColors.successGreen,
          ),
        );
        Navigator.of(context).pop();
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final currentUser = ref.watch(currentAppUserProvider).valueOrNull;
    final events = ref.watch(eventsStreamProvider).valueOrNull ?? [];
    final liveEvent = events.firstWhere(
      (e) => e.id == event.id,
      orElse: () => event,
    );
    final attendanceAsync =
        ref.watch(eventAttendanceStreamProvider(liveEvent.id));

    final canEdit = currentUser?.isMainAdmin == true ||
        (currentUser?.permissions?.canEditEvent ?? false);
    final canCancel = currentUser?.isMainAdmin == true ||
        (currentUser?.permissions?.canCancelEvent ?? false);
    final canTakeAttendance = currentUser?.isMainAdmin == true ||
        (currentUser?.permissions?.canTakeAttendance ?? false);

    return Scaffold(
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
          CurvedMaroonHeader(
            title: liveEvent.name,
            actions: [
              IconButton(
                icon: const Icon(Icons.share_outlined, color: Colors.white),
                onPressed: () {
                  final text =
                      'NAND KISHOR MANDAL LOYADHAM\nEvent: ${liveEvent.name}\nDate: ${liveEvent.date} • ${liveEvent.time}\nVenue: ${liveEvent.venue}'
                      '${liveEvent.description.isNotEmpty ? '\n\n${liveEvent.description}' : ''}';
                  Share.share(text, subject: liveEvent.name);
                },
              ),
              if (canEdit)
                IconButton(
                  icon: const Icon(Icons.edit_outlined, color: Colors.white),
                  onPressed: () => context.push(
                    '/events/${liveEvent.id}/edit',
                    extra: liveEvent,
                  ),
                ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
          if (liveEvent.displayBannerUrl != null) ...[
            GestureDetector(
              onTap: () => _openEventPhoto(
                context,
                liveEvent.displayBannerUrl!,
                liveEvent.name,
              ),
              child: Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: const LinearGradient(
                    colors: AppColors.goldMetallicGradient,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.goldDeep.withValues(alpha: 0.35),
                      offset: const Offset(0, 4),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Image.network(
                      liveEvent.displayBannerUrl!,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ),
          ],
          // Hero Event Header Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primaryMaroon, AppColors.primaryDarkMaroon],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TranslatedText(
                  liveEvent.name,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(Icons.calendar_today,
                        size: 15, color: AppColors.accentGold),
                    const SizedBox(width: 8),
                    Text(
                      '${liveEvent.date} • ${liveEvent.time}',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined,
                        size: 16, color: AppColors.accentGold),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TranslatedText(
                        liveEvent.venue,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
                if (liveEvent.description.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  TranslatedText(
                    liveEvent.description,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          attendanceAsync.when(
            data: (records) {
              final present = records
                  .where((r) => r.status == AttendanceStatus.present)
                  .length;
              final online = records
                  .where((r) =>
                      r.status == AttendanceStatus.present &&
                      r.attendanceType == AttendanceType.online)
                  .length;
              final offline = records
                  .where((r) =>
                      r.status == AttendanceStatus.present &&
                      r.attendanceType == AttendanceType.offline)
                  .length;
              final absent = records
                  .where((r) => r.status == AttendanceStatus.absent)
                  .length;
              final leave = records
                  .where((r) => r.status == AttendanceStatus.leave)
                  .length;
              final total = records.length;
              final pct = total == 0 ? 0.0 : (present / total) * 100;

              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            l10n.attendanceSummaryTitle,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${pct.toStringAsFixed(1)}%',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryMaroon,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        value: total == 0 ? 0 : present / total,
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          StatusBadge(
                            label: '${l10n.statusPresent}: $present',
                            color: AppColors.successGreen,
                          ),
                          StatusBadge(
                            label: '${l10n.statusAbsent}: $absent',
                            color: AppColors.errorRed,
                          ),
                          StatusBadge(
                            label: '${l10n.statusLeave}: $leave',
                            color: AppColors.warningOrange,
                          ),
                          if (online > 0)
                            StatusBadge(
                              label: '${l10n.presentOnline}: $online',
                              color: AppColors.forestGreen,
                            ),
                          if (offline > 0)
                            StatusBadge(
                              label: '${l10n.presentOffline}: $offline',
                              color: AppColors.forestGreen,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
            loading: () => const LinearProgressIndicator(),
            error: (_, __) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 16),
          if (liveEvent.status == EventStatus.planned &&
              SupabaseConfig.isConfigured)
            FutureBuilder<List<dynamic>>(
              future: SupabaseConfig.runWithAuthRetry(
                () => Supabase.instance.client
                    .from('event_rsvps')
                    .select('status')
                    .eq('event_id', liveEvent.id),
              ),
              builder: (context, rsvpSnap) {
                final list = rsvpSnap.data ?? const [];
                final yesCount =
                    list.where((r) => (r as Map)['status'] == 'yes').length;
                final noCount =
                    list.where((r) => (r as Map)['status'] == 'no').length;
                if (yesCount == 0 && noCount == 0) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: RoyalFiligreeCard(
                    glowColor: AppColors.royalSapphire,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.how_to_vote_outlined,
                          color: AppColors.primaryMaroon,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.localeName == 'gu'
                                ? 'સભા RSVP (પ્રસાદ/આસન ગણતરી): આવનાર $yesCount • નહીં આવનાર $noCount'
                                : 'Sabha RSVP: Yes $yesCount • No $noCount',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: AppColors.primaryMaroon,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

          if (canTakeAttendance && liveEvent.status != EventStatus.cancelled)
            ElevatedButton.icon(
              onPressed: () => context.push(
                '/events/${liveEvent.id}/attendance',
                extra: liveEvent,
              ),
              icon: const Icon(Icons.fact_check_outlined),
              label: Text(l10n.takeAttendance),
            ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => context.push(
              '/events/${liveEvent.id}/reminders',
              extra: {
                'event': liveEvent,
                'template': ReminderTemplateType.reminder,
              },
            ),
            icon: const Icon(Icons.notifications_active_outlined),
            label: Text(l10n.sendReminder),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => context.push(
              '/events/${liveEvent.id}/absent',
              extra: liveEvent,
            ),
            icon: const Icon(Icons.phone_missed_outlined),
            label: Text(l10n.absentMembers),
          ),
          if (canCancel && liveEvent.status == EventStatus.planned) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _confirmCancel(context, ref, l10n, liveEvent),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.errorRed,
                side: const BorderSide(color: AppColors.errorRed),
              ),
              icon: const Icon(Icons.cancel_outlined),
              label: Text(l10n.cancelEvent),
            ),
          ],
          if (canEdit) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => context.push(
                '/events/${liveEvent.id}/edit',
                extra: liveEvent,
              ),
              icon: const Icon(Icons.edit_outlined),
              label: Text(
                l10n.localeName == 'gu'
                    ? 'કાર્યક્રમનું નામ / લખાણ / ફોટો સુધારો'
                    : 'Edit Event Name / Details / Photo',
              ),
            ),
          ],
          if (SupabaseConfig.isConfigured) ...[
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  l10n.localeName == 'gu'
                      ? 'કાર્યક્રમના ફોટા'
                      : 'Event Photos',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryMaroon,
                  ),
                ),
                if (currentUser?.isMainAdmin == true ||
                    (currentUser?.permissions?.canCreateEvent ?? false) ||
                    canEdit)
                  TextButton.icon(
                    onPressed: () => _uploadEventPhotos(context, l10n, liveEvent),
                    icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                    label: Text(
                      l10n.localeName == 'gu' ? 'ફોટા ઉમેરો' : 'Add Photos',
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            StreamBuilder<List<Map<String, dynamic>>>(
              stream: resilientRealtimeStream(
                () => Supabase.instance.client
                    .from('gallery_photos')
                    .stream(primaryKey: ['id'])
                    .eq('event_id', liveEvent.id)
                    .order('created_at', ascending: false),
                restFallback: () async {
                  final rows = await SupabaseConfig.runWithAuthRetry(
                    () => Supabase.instance.client
                        .from('gallery_photos')
                        .select()
                        .eq('event_id', liveEvent.id)
                        .order('created_at', ascending: false),
                  );
                  return List<Map<String, dynamic>>.from(rows as List);
                },
              ),
              builder: (context, snap) {
                final photos = snap.data ?? [];
                if (photos.isEmpty) {
                  return Card(
                    color: AppColors.surfaceCream,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        l10n.localeName == 'gu'
                            ? 'આ કાર્યક્રમના કોઈ ફોટા હજુ અપલોડ થયા નથી.'
                            : 'No photos uploaded for this event yet.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                    ),
                  );
                }
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: photos.length,
                  itemBuilder: (_, idx) {
                    final row = photos[idx];
                    final photoId = row['id'] as String? ?? '';
                    final url = row['image_url'] as String? ?? '';
                    final title = row['title'] as String? ?? liveEvent.name;
                    final canManage =
                        currentUser?.isMainAdmin == true || canEdit;
                    return InkWell(
                      onTap: () => _openEventPhoto(
                        context,
                        url,
                        title,
                        photoId: photoId,
                        canManage: canManage,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          url,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            color: AppColors.surfaceCream,
                            child: const Icon(Icons.broken_image_outlined),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ],
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}
