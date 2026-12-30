import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import '../../../core/widgets/vibhag_switcher_pill.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../chat/data/chat_repository.dart';
import '../../events/data/event_repository.dart';
import '../../events/domain/event_model.dart';

class _GalleryItem {
  final String? id;
  final String? assetPath;
  final String? networkUrl;
  final String title;
  final String category; // 'photos' | 'events'
  final String? eventId;
  final DateTime? createdAt;

  const _GalleryItem({
    this.id,
    this.assetPath,
    this.networkUrl,
    required this.title,
    required this.category,
    this.eventId,
    this.createdAt,
  });
}

class _GalleryAlbum {
  final String key;
  final String title;
  final String subtitle;
  final String kind; // 'event' | 'general'
  final String? eventId;
  final List<_GalleryItem> photos;

  const _GalleryAlbum({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.kind,
    this.eventId,
    required this.photos,
  });
}

class GalleryScreen extends ConsumerStatefulWidget {
  final bool showBackButton;
  const GalleryScreen({super.key, this.showBackButton = true});

  @override
  ConsumerState<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends ConsumerState<GalleryScreen> {
  String _selectedTab = 'all'; // 'all' | 'events' | 'general'
  String? _openAlbumKey;
  String? _openAlbumTitle;
  String? _openAlbumEventId;
  bool _isUploading = false;

  static const List<_GalleryItem> _builtInItems = [
    _GalleryItem(
      assetPath: 'assets/images/banner_1.jpg',
      title: 'Mandal Satsang Sabha',
      category: 'photos',
    ),
    _GalleryItem(
      assetPath: 'assets/images/banner_2.jpg',
      title: 'Loyadham Sabha Hall',
      category: 'events',
    ),
    _GalleryItem(
      assetPath: 'assets/images/splash_screen.jpg',
      title: 'Shree Nand Kishor Mandir',
      category: 'photos',
    ),
    _GalleryItem(
      assetPath: 'assets/images/mandal_logo.jpg',
      title: 'Nand Kishor Mandal Emblem',
      category: 'photos',
    ),
  ];

  Future<void> _uploadPhotos() async {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final activeVibhag = ref.read(activeVibhagProvider);
    final events = (ref.read(eventsStreamProvider).valueOrNull ?? [])
        .where((e) => e.vibhag == activeVibhag)
        .toList();

    final picker = ImagePicker();
    final xFiles = await picker.pickMultiImage(
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (xFiles.isEmpty || !mounted) return;

    final titleCtrl = TextEditingController(
      text: (_openAlbumEventId == null &&
              _openAlbumTitle != null &&
              _openAlbumKey != 'builtin:mandal')
          ? _openAlbumTitle!
          : '',
    );
    String category = _openAlbumEventId != null ? 'events' : 'photos';
    String? chosenEventId =
        events.any((e) => e.id == _openAlbumEventId) ? _openAlbumEventId : null;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            isGu
                ? '${xFiles.length} ફોટો આલ્બમમાં ઉમેરો'
                : 'Add ${xFiles.length} Photo(s) to Album',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: InputDecoration(
                    labelText: isGu
                        ? 'આલ્બમનું નામ (દા.ત. શરદ પૂનમ સભા)'
                        : 'Album Name (e.g. Sharad Poonam Sabha)',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  value: chosenEventId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText:
                        isGu ? 'કાર્યક્રમ (વૈકલ્પિક)' : 'Event (Optional)',
                  ),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(
                        isGu ? 'સામાન્ય મંડળ ફોટો' : 'General Mandal Photo',
                      ),
                    ),
                    ...events.map(
                      (e) => DropdownMenuItem<String?>(
                        value: e.id,
                        child: Text(
                          '${e.name} (${e.date})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setDialogState(() {
                      chosenEventId = v;
                      category = v != null ? 'events' : 'photos';
                    });
                  },
                ),
                if (chosenEventId == null) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: category,
                    decoration: InputDecoration(
                      labelText: isGu ? 'કેટેગરી' : 'Category',
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'photos',
                        child: Text(isGu ? 'ફોટા' : 'Photos'),
                      ),
                      DropdownMenuItem(
                        value: 'events',
                        child: Text(isGu ? 'કાર્યક્રમો' : 'Events'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => category = v);
                    },
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.cancel),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(minimumSize: const Size(90, 40)),
              child: Text(isGu ? 'અપલોડ' : 'Upload'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isUploading = true);
    try {
      final client = Supabase.instance.client;
      String? eventName;
      if (chosenEventId != null) {
        for (final e in events) {
          if (e.id == chosenEventId) {
            eventName = e.name;
            break;
          }
        }
      }
      final baseTitle = titleCtrl.text.trim().isNotEmpty
          ? titleCtrl.text.trim()
          : (eventName ??
              (isGu ? 'મંડળ ફોટો આલ્બમ' : 'Mandal Photo Album'));

      var uploadedCount = 0;
      String? firstUploadedUrl;
      for (final xFile in xFiles) {
        final bytes = await xFile.readAsBytes();
        final ts = DateTime.now().microsecondsSinceEpoch;
        final path = chosenEventId != null
            ? 'gallery/events/$chosenEventId/photo_$ts.jpg'
            : 'gallery/gallery_$ts.jpg';

        await client.storage.from('member-photos').uploadBinary(
              path,
              bytes,
              fileOptions:
                  const FileOptions(upsert: true, contentType: 'image/jpeg'),
            );
        final url = client.storage.from('member-photos').getPublicUrl(path);
        firstUploadedUrl ??= url;

        await client.from('gallery_photos').insert({
          'title': xFiles.length > 1
              ? '$baseTitle (${uploadedCount + 1})'
              : baseTitle,
          'category': chosenEventId != null ? 'events' : category,
          'event_id': chosenEventId,
          'image_url': url,
          'created_by': client.auth.currentUser?.id,
        });
        uploadedCount++;
      }

      if (uploadedCount > 0) {
        await ChatRepository(client).announceMediaUpload(
          mediaKind: 'gallery',
          title: uploadedCount > 1
              ? '$baseTitle ($uploadedCount ફોટા)'
              : baseTitle,
          eventId: chosenEventId,
          imageUrl: firstUploadedUrl,
        );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isGu
                  ? '$uploadedCount ફોટો ગૅલેરીમાં અપલોડ થયા!'
                  : '$uploadedCount photo(s) uploaded to Gallery!',
            ),
            backgroundColor: AppColors.successGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Upload failed: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<Uint8List> _loadItemBytes(_GalleryItem item) async {
    if (item.networkUrl != null) {
      final res = await http
          .get(Uri.parse(item.networkUrl!))
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        throw Exception('HTTP ${res.statusCode}');
      }
      return res.bodyBytes;
    }
    final bd = await rootBundle.load(item.assetPath!);
    return bd.buffer.asUint8List();
  }

  Future<void> _downloadPhoto(_GalleryItem item, bool isGu) async {
    try {
      final bytes = await _loadItemBytes(item);
      final safeName = item.title
          .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final fileName =
          '${safeName.isEmpty ? 'mandal_photo' : safeName}_${DateTime.now().millisecondsSinceEpoch}.jpg';

      File? savedFile;
      if (!kIsWeb && Platform.isAndroid) {
        try {
          final dlDir = Directory('/storage/emulated/0/Download/NandKishorMandal');
          if (!await dlDir.exists()) {
            await dlDir.create(recursive: true);
          }
          final candidate = File('${dlDir.path}/$fileName');
          await candidate.writeAsBytes(bytes);
          savedFile = candidate;
        } catch (_) {
          final extDir = await getExternalStorageDirectory();
          if (extDir != null) {
            final candidate = File('${extDir.path}/$fileName');
            await candidate.writeAsBytes(bytes);
            savedFile = candidate;
          }
        }
      }
      if (savedFile == null) {
        final docsDir = await getApplicationDocumentsDirectory();
        final candidate = File('${docsDir.path}/$fileName');
        await candidate.writeAsBytes(bytes);
        savedFile = candidate;
      }

      if (!mounted) return;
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
              Share.shareXFiles([XFile(savedFile!.path)], text: item.title);
            },
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isGu ? 'ડાઉનલોડ નિષ્ફળ: $e' : 'Download failed: $e',
          ),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  Future<void> _sharePhotoFile(_GalleryItem item, bool isGu) async {
    try {
      final bytes = await _loadItemBytes(item);
      final tempDir = await getTemporaryDirectory();
      final tmpFile = File(
        '${tempDir.path}/share_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await tmpFile.writeAsBytes(bytes);
      await Share.shareXFiles(
        [XFile(tmpFile.path)],
        text: 'નંદ કિશોર મંડળ લોયાધામ • ${item.title}',
      );
    } catch (_) {
      final fallback = item.networkUrl != null
          ? '${item.title}\n${item.networkUrl}'
          : 'NAND KISHOR MANDAL LOYADHAM — ${item.title}';
      await Share.share(fallback);
    }
  }

  Future<void> _deletePhoto(_GalleryItem item, bool isGu) async {
    if (item.id == null || item.id!.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isGu ? 'ફોટો ડિલીટ કરો?' : 'Delete Photo?'),
        content: Text(
          isGu
              ? '"${item.title}" ફોટો ગેલેરીમાંથી કાયમ માટે દૂર થઈ જશે.'
              : '"${item.title}" will be permanently removed from Gallery.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isGu ? 'રદ કરો' : 'Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.errorRed,
              minimumSize: const Size(96, 40),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isGu ? 'ડિલીટ' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await Supabase.instance.client
          .from('gallery_photos')
          .delete()
          .eq('id', item.id!);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isGu ? 'ફોટો ડિલીટ થયો.' : 'Photo deleted.'),
          backgroundColor: AppColors.successGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    }
  }

  Widget _pillTab(String key, String label) {
    final selected = _selectedTab == key;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: () => setState(() {
          _selectedTab = key;
          _openAlbumKey = null;
          _openAlbumTitle = null;
          _openAlbumEventId = null;
        }),
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            gradient: selected
                ? const LinearGradient(colors: AppColors.maroonRoyalGradient)
                : const LinearGradient(
                    colors: [Color(0xFFFFFFFF), Color(0xFFF6E9CC)],
                  ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected ? AppColors.goldBright : AppColors.goldBorder,
              width: 1.3,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.goldDeep.withValues(alpha: 0.25),
                offset: const Offset(0, 2),
                blurRadius: 4,
              ),
            ],
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: selected ? AppColors.goldLight : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }

  void _openFullScreen(
    List<_GalleryItem> allVisible,
    int initialIndex,
    bool canDelete,
    bool isGu,
  ) {
    final controller = PageController(initialPage: initialIndex);
    var currentIdx = initialIndex;
    var busyAction = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final current = allVisible[currentIdx];
          return Dialog(
            backgroundColor: Colors.black,
            insetPadding: const EdgeInsets.all(8),
            child: Stack(
              children: [
                PageView.builder(
                  controller: controller,
                  itemCount: allVisible.length,
                  onPageChanged: (i) => setDialogState(() => currentIdx = i),
                  itemBuilder: (_, i) {
                    final item = allVisible[i];
                    return InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 4.0,
                      child: Center(
                        child: item.networkUrl != null
                            ? Image.network(item.networkUrl!, fit: BoxFit.contain)
                            : Image.asset(item.assetPath!, fit: BoxFit.contain),
                      ),
                    );
                  },
                ),
                Positioned(
                  top: 8,
                  left: 12,
                  right: 8,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.goldBright),
                        ),
                        child: Text(
                          '${currentIdx + 1} / ${allVisible.length}',
                          style: const TextStyle(
                            color: AppColors.goldLight,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: isGu ? 'ડાઉનલોડ કરો' : 'Download Photo',
                        icon: busyAction
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons.download_rounded,
                                color: AppColors.goldLight,
                              ),
                        onPressed: busyAction
                            ? null
                            : () async {
                                setDialogState(() => busyAction = true);
                                await _downloadPhoto(current, isGu);
                                if (ctx.mounted) {
                                  setDialogState(() => busyAction = false);
                                }
                              },
                      ),
                      IconButton(
                        tooltip: isGu ? 'ફોટો શેર કરો' : 'Share Photo',
                        icon: const Icon(Icons.share, color: Colors.white),
                        onPressed: busyAction
                            ? null
                            : () async {
                                setDialogState(() => busyAction = true);
                                await _sharePhotoFile(current, isGu);
                                if (ctx.mounted) {
                                  setDialogState(() => busyAction = false);
                                }
                              },
                      ),
                      if (canDelete && current.id != null)
                        IconButton(
                          tooltip: isGu ? 'ડિલીટ કરો' : 'Delete',
                          icon: const Icon(
                            Icons.delete_forever_outlined,
                            color: Colors.redAccent,
                          ),
                          onPressed: () async {
                            Navigator.of(ctx).pop();
                            await _deletePhoto(current, isGu);
                          },
                        ),
                      IconButton(
                        icon: const Icon(
                          Icons.close,
                          color: Colors.white,
                          size: 28,
                        ),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 14,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: TranslatedText(
                      current.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _normalizeAlbumBaseTitle(String raw, bool isGu) {
    final cleaned = raw.replaceFirst(RegExp(r'\s*\(\d+\)$'), '').trim();
    if (cleaned.isEmpty) {
      return isGu ? 'મંડળ ફોટો આલ્બમ' : 'Mandal Photo Album';
    }
    return cleaned;
  }

  List<_GalleryAlbum> _buildAlbumList(
    List<_GalleryItem> remoteItems,
    List<MandalEvent> vibhagEvents,
    List<MandalEvent> allEvents,
    bool isGu,
  ) {
    final vibhagEventMap = {for (final e in vibhagEvents) e.id: e};
    final allEventMap = {for (final e in allEvents) e.id: e};

    final eventGrouped = <String, List<_GalleryItem>>{};
    final generalGrouped = <String, List<_GalleryItem>>{};
    final generalDisplayTitles = <String, String>{};

    for (final item in remoteItems) {
      final evId = item.eventId;
      if (evId != null && evId.isNotEmpty) {
        if (vibhagEventMap.containsKey(evId)) {
          eventGrouped.putIfAbsent(evId, () => []).add(item);
        } else if (!allEventMap.containsKey(evId)) {
          // Event deleted/orphaned -> group by base title
          final title = _normalizeAlbumBaseTitle(item.title, isGu);
          final gKey = 'general:${title.toLowerCase()}';
          generalDisplayTitles.putIfAbsent(gKey, () => title);
          generalGrouped.putIfAbsent(gKey, () => []).add(item);
        }
      } else {
        final title = _normalizeAlbumBaseTitle(item.title, isGu);
        final gKey = 'general:${title.toLowerCase()}';
        generalDisplayTitles.putIfAbsent(gKey, () => title);
        generalGrouped.putIfAbsent(gKey, () => []).add(item);
      }
    }

    final albums = <_GalleryAlbum>[];

    for (final ev in vibhagEvents) {
      final photos = eventGrouped[ev.id];
      if (photos == null || photos.isEmpty) continue;
      albums.add(
        _GalleryAlbum(
          key: 'event:${ev.id}',
          title: ev.name,
          subtitle: ev.date,
          kind: 'event',
          eventId: ev.id,
          photos: photos,
        ),
      );
    }

    for (final entry in generalGrouped.entries) {
      final photos = entry.value;
      final latestDate = photos.first.createdAt;
      final sub = latestDate != null
          ? '${latestDate.day.toString().padLeft(2, '0')}/${latestDate.month.toString().padLeft(2, '0')}/${latestDate.year}'
          : (isGu ? 'મંડળ આલ્બમ' : 'Mandal Album');
      albums.add(
        _GalleryAlbum(
          key: entry.key,
          title: generalDisplayTitles[entry.key] ??
              (isGu ? 'મંડળ આલ્બમ' : 'Mandal Album'),
          subtitle: sub,
          kind: 'general',
          photos: photos,
        ),
      );
    }

    if (_selectedTab == 'events') {
      return albums.where((a) => a.kind == 'event').toList();
    }
    if (_selectedTab == 'general') {
      return albums.where((a) => a.kind == 'general').toList();
    }
    return albums;
  }

  Widget _buildAlbumsGrid(
    List<_GalleryAlbum> albums,
    bool isGu,
  ) {
    if (albums.isEmpty) {
      return EmptyStateView(
        icon: Icons.photo_album_outlined,
        message: isGu
            ? 'હજુ કોઈ આલ્બમ બનેલ નથી'
            : 'No photo albums yet',
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 88),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.82,
      ),
      itemCount: albums.length,
      itemBuilder: (context, index) {
        final album = albums[index];
        final cover = album.photos.first;
        return Animated3DEntrance(
          index: index,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              setState(() {
                _openAlbumKey = album.key;
                _openAlbumTitle = album.title;
                _openAlbumEventId = album.eventId;
              });
            },
            child: Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFFFFFF), Color(0xFFF6E9CC)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.goldBright, width: 1.6),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.goldDeep.withValues(alpha: 0.4),
                    offset: const Offset(0, 4),
                    blurRadius: 0,
                  ),
                  BoxShadow(
                    color: AppColors.primaryDarkMaroon.withValues(alpha: 0.14),
                    offset: const Offset(0, 6),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(16),
                          ),
                          child: cover.networkUrl != null
                              ? Image.network(
                                  cover.networkUrl!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const Center(
                                    child: Icon(
                                      Icons.photo_album_outlined,
                                      color: AppColors.primaryMaroon,
                                      size: 36,
                                    ),
                                  ),
                                )
                              : Image.asset(
                                  cover.assetPath!,
                                  fit: BoxFit.cover,
                                ),
                        ),
                        Positioned(
                          left: 8,
                          top: 8,
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              album.kind == 'event'
                                  ? Icons.event_outlined
                                  : Icons.photo_album_outlined,
                              color: AppColors.goldLight,
                              size: 14,
                            ),
                          ),
                        ),
                        Positioned(
                          right: 8,
                          top: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryMaroon
                                  .withValues(alpha: 0.9),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.goldLight),
                            ),
                            child: Text(
                              isGu
                                  ? '${album.photos.length} ફોટા'
                                  : '${album.photos.length} photos',
                              style: const TextStyle(
                                color: AppColors.goldLight,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 7, 8, 8),
                    child: Column(
                      children: [
                        TranslatedText(
                          album.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          album.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAlbumPhotosGrid(
    _GalleryAlbum album,
    bool canDelete,
    bool isGu,
  ) {
    final photos = album.photos;
    if (photos.isEmpty) {
      return EmptyStateView(
        icon: Icons.photo_library_outlined,
        message: isGu ? 'આ આલ્બમમાં કોઈ ફોટા નથી' : 'No photos in this album',
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surfaceCream,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.goldBorder),
            ),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: AppColors.primaryMaroon,
                  ),
                  tooltip: isGu ? 'બધા આલ્બમ' : 'All Albums',
                  onPressed: () {
                    setState(() {
                      _openAlbumKey = null;
                      _openAlbumTitle = null;
                      _openAlbumEventId = null;
                    });
                  },
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TranslatedText(
                        album.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14.5,
                          color: AppColors.primaryMaroon,
                        ),
                      ),
                      Text(
                        isGu
                            ? '${photos.length} ફોટા • ${album.subtitle}'
                            : '${photos.length} photos • ${album.subtitle}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.85,
            ),
            itemCount: photos.length,
            itemBuilder: (context, index) {
              final item = photos[index];
              return Animated3DEntrance(
                index: index,
                child: InkWell(
                  onTap: () => _openFullScreen(photos, index, canDelete, isGu),
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFFFFFF), Color(0xFFF6E9CC)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: AppColors.goldBright,
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.goldDeep.withValues(alpha: 0.38),
                          blurRadius: 0,
                          offset: const Offset(0, 4),
                        ),
                        BoxShadow(
                          color: AppColors.primaryDarkMaroon
                              .withValues(alpha: 0.12),
                          blurRadius: 8,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(16),
                            ),
                            child: item.networkUrl != null
                                ? Image.network(
                                    item.networkUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Center(
                                      child: Icon(
                                        Icons.broken_image_outlined,
                                        color: AppColors.primaryMaroon,
                                      ),
                                    ),
                                  )
                                : Image.asset(
                                    item.assetPath!,
                                    fit: BoxFit.cover,
                                  ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 7,
                          ),
                          child: TranslatedText(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildAlbumContent(
    List<_GalleryItem> remoteItems,
    List<MandalEvent> vibhagEvents,
    List<MandalEvent> allEvents,
    bool canDelete,
    bool isGu,
  ) {
    final albums = _buildAlbumList(remoteItems, vibhagEvents, allEvents, isGu);
    if (_openAlbumKey != null) {
      final matched = albums.where((a) => a.key == _openAlbumKey).toList();
      if (matched.isNotEmpty) {
        return _buildAlbumPhotosGrid(matched.first, canDelete, isGu);
      }
    }
    return _buildAlbumsGrid(albums, isGu);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final activeVibhag = ref.watch(activeVibhagProvider);
    final canUpload = user?.isMainAdmin == true ||
        (user?.permissions?.canCreateEvent ?? false) ||
        (user?.permissions?.canEditEvent ?? false);
    final canDelete = user?.isMainAdmin == true;

    final allEvents = ref.watch(eventsStreamProvider).valueOrNull ?? [];
    final events = allEvents.where((e) => e.vibhag == activeVibhag).toList();

    return PopScope(
      canPop: _openAlbumKey == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _openAlbumKey != null) {
          setState(() {
            _openAlbumKey = null;
            _openAlbumTitle = null;
            _openAlbumEventId = null;
          });
        }
      },
      child: Scaffold(
        floatingActionButton: canUpload
            ? FloatingActionButton.extended(
                onPressed: _isUploading ? null : _uploadPhotos,
                backgroundColor: AppColors.primaryMaroon,
                foregroundColor: AppColors.goldLight,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: Text(isGu ? 'ફોટા ઉમેરો' : 'Add Photos'),
              )
            : null,
        body: RoyalBackgroundCanvas(
          child: Column(
            children: [
            CurvedMaroonHeader(
              title: isGu ? 'ગેલેરી આલ્બમ' : 'Gallery Albums',
              leading: widget.showBackButton ? null : const SizedBox(width: 40),
            ),
            if (_isUploading)
              const LinearProgressIndicator(
                color: AppColors.accentGold,
                minHeight: 3,
              ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: VibhagSwitcherPill(),
              ),
            ),
            if (_openAlbumKey == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _pillTab('all', isGu ? 'બધા આલ્બમ' : 'All Albums'),
                      _pillTab('events', isGu ? 'કાર્યક્રમ આલ્બમ' : 'Event Albums'),
                      _pillTab('general', isGu ? 'મંડળ આલ્બમ' : 'Mandal Albums'),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: SupabaseConfig.isConfigured
                  ? StreamBuilder<List<Map<String, dynamic>>>(
                      stream: resilientRealtimeStream(
                        () => Supabase.instance.client
                            .from('gallery_photos')
                            .stream(primaryKey: ['id'])
                            .order('created_at', ascending: false),
                        restFallback: () async {
                          final rows = await SupabaseConfig.runWithAuthRetry(
                            () => Supabase.instance.client
                                .from('gallery_photos')
                                .select()
                                .order('created_at', ascending: false),
                          );
                          return List<Map<String, dynamic>>.from(rows as List);
                        },
                      ),
                      builder: (context, snapshot) {
                        final remoteRows = snapshot.data ?? [];
                        final remoteItems = remoteRows
                            .map(
                              (r) => _GalleryItem(
                                id: r['id'] as String?,
                                networkUrl: r['image_url'] as String?,
                                title: r['title'] as String? ?? 'Mandal Photo',
                                category: r['category'] as String? ?? 'photos',
                                eventId: r['event_id'] as String?,
                                createdAt: r['created_at'] != null
                                    ? DateTime.tryParse(
                                        r['created_at'].toString())
                                    : null,
                              ),
                            )
                            .toList();

                        return _buildAlbumContent(
                          remoteItems,
                          events,
                          allEvents,
                          canDelete,
                          isGu,
                        );
                      },
                    )
                  : _buildAlbumContent(
                      const [],
                      events,
                      allEvents,
                      canDelete,
                      isGu,
                    ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}
