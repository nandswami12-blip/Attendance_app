import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/widgets/app_ui.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../chat/data/chat_repository.dart';

class _VideoItem {
  final String? id;
  final String title;
  final String category; // 'featured'
  final String duration;
  final String subtitle;
  final String thumbnailAsset;
  final String youtubeUrl;

  const _VideoItem({
    this.id,
    required this.title,
    required this.category,
    required this.duration,
    required this.subtitle,
    required this.thumbnailAsset,
    required this.youtubeUrl,
  });

  String? get youtubeThumbnailUrl {
    final uri = Uri.tryParse(youtubeUrl.trim());
    if (uri == null) return null;
    String? videoId;
    if (uri.host.contains('youtu.be') && uri.pathSegments.isNotEmpty) {
      videoId = uri.pathSegments.first;
    } else if (uri.queryParameters['v'] != null &&
        uri.queryParameters['v']!.isNotEmpty) {
      videoId = uri.queryParameters['v'];
    } else if (uri.pathSegments.length >= 2 &&
        (uri.pathSegments.first == 'shorts' ||
            uri.pathSegments.first == 'live' ||
            uri.pathSegments.first == 'embed')) {
      videoId = uri.pathSegments[1];
    }
    if (videoId == null || videoId.isEmpty) return null;
    return 'https://img.youtube.com/vi/$videoId/hqdefault.jpg';
  }
}

class _VideoAlbum {
  final String key;
  final String title;
  final String category;
  final List<_VideoItem> videos;

  const _VideoAlbum({
    required this.key,
    required this.title,
    required this.category,
    required this.videos,
  });
}

class VideosScreen extends ConsumerStatefulWidget {
  const VideosScreen({super.key});

  @override
  ConsumerState<VideosScreen> createState() => _VideosScreenState();
}

class _VideosScreenState extends ConsumerState<VideosScreen> {
  String _selectedTab = 'all'; // 'all' | 'featured'
  String? _openAlbumKey;
  String? _openAlbumTitle;
  String? _openAlbumCategory;

  static const List<_VideoItem> _builtInVideos = [
    _VideoItem(
      title: 'Shree Nand Kishor Mandal Sabha',
      category: 'featured',
      duration: '15:37',
      subtitle: 'Loyadham • Satsang Sabha',
      thumbnailAsset: 'assets/images/banner_2.jpg',
      youtubeUrl:
          'https://www.youtube.com/results?search_query=Loyadham+Swaminarayan',
    ),
    _VideoItem(
      title: 'Mahotsav Highlights',
      category: 'featured',
      duration: '10:32',
      subtitle: 'Loyadham • Utsav',
      thumbnailAsset: 'assets/images/banner_2.jpg',
      youtubeUrl:
          'https://www.youtube.com/results?search_query=Loyadham+Mahotsav',
    ),
  ];

  String _categoryLabel(String category, bool isGu) {
    return isGu ? 'ખાસ' : 'Featured';
  }

  String _defaultAlbumTitleForCategory(String category, bool isGu) {
    return isGu ? 'મંડળ સત્સંગ અને ઉત્સવ' : 'Mandal Satsang & Utsav';
  }

  String _resolveAlbumTitle(_VideoItem v, bool isGu) {
    final sub = v.subtitle.trim();
    if (sub.isNotEmpty &&
        !sub.toLowerCase().startsWith('loyadham •') &&
        sub.toLowerCase() != 'loyadham') {
      return sub;
    }
    return _defaultAlbumTitleForCategory(v.category, isGu);
  }

  List<_VideoAlbum> _buildAlbums(List<_VideoItem> items, bool isGu) {
    final grouped = <String, List<_VideoItem>>{};
    final displayTitles = <String, String>{};
    final albumCategories = <String, String>{};

    for (final v in items) {
      if (_selectedTab != 'all' && v.category != _selectedTab) continue;
      final title = _resolveAlbumTitle(v, isGu);
      final key = '${v.category}:${title.toLowerCase()}';
      displayTitles.putIfAbsent(key, () => title);
      albumCategories.putIfAbsent(key, () => v.category);
      grouped.putIfAbsent(key, () => []).add(v);
    }

    return grouped.entries
        .map(
          (e) => _VideoAlbum(
            key: e.key,
            title: displayTitles[e.key] ?? '',
            category: albumCategories[e.key] ?? 'featured',
            videos: e.value,
          ),
        )
        .toList();
  }

  Future<void> _showAddVideoDialog() async {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final formKey = GlobalKey<FormState>();
    final albumCtrl = TextEditingController(text: _openAlbumTitle ?? '');
    final titleCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final durationCtrl = TextEditingController(text: '10:00');
    String category = _openAlbumCategory ?? 'featured';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(isGu ? 'આલ્બમમાં વિડિઓ ઉમેરો' : 'Add Video to Album'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: albumCtrl,
                    decoration: InputDecoration(
                      labelText: isGu
                          ? 'આલ્બમનું નામ (દા.ત. શરદ પૂનમ સભા)'
                          : 'Album Name (e.g. Sharad Poonam Sabha)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: titleCtrl,
                    decoration: InputDecoration(
                      labelText: isGu ? 'વિડિઓનું નામ' : 'Video Title',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? l10n.fieldRequired
                        : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: urlCtrl,
                    decoration: const InputDecoration(labelText: 'YouTube URL'),
                    validator: (v) => (v == null || !v.contains('http'))
                        ? (isGu ? 'માન્ય YouTube લિંક લખો' : 'Enter valid URL')
                        : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: durationCtrl,
                    decoration: InputDecoration(
                      labelText: isGu ? 'સમય' : 'Duration',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.cancel),
            ),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.of(ctx).pop(true);
                }
              },
              style: ElevatedButton.styleFrom(minimumSize: const Size(90, 40)),
              child: Text(isGu ? 'ઉમેરો' : 'Add'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      final client = Supabase.instance.client;
      final videoTitle = titleCtrl.text.trim();
      final albumName = albumCtrl.text.trim().isNotEmpty
          ? albumCtrl.text.trim()
          : _defaultAlbumTitleForCategory(category, isGu);

      await client.from('mandal_videos').insert({
        'title': videoTitle,
        'category': category,
        'duration': durationCtrl.text.trim(),
        'subtitle': albumName,
        'youtube_url': urlCtrl.text.trim(),
        'created_by': client.auth.currentUser?.id,
      });
      await ChatRepository(client).announceMediaUpload(
        mediaKind: 'video',
        title: '$albumName — $videoTitle',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isGu ? 'વિડિઓ આલ્બમમાં ઉમેરાયો!' : 'Video added to album!',
            ),
            backgroundColor: AppColors.successGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed: $e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _deleteVideo(_VideoItem item, bool isGu) async {
    if (item.id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isGu ? 'વિડિઓ ડિલીટ કરો?' : 'Delete Video?'),
        content: Text(
          isGu
              ? 'શું તમે "${item.title}" ને કાયમ માટે દૂર કરવા માંગો છો?'
              : 'Remove "${item.title}" permanently?',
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
    if (confirmed != true) return;
    try {
      await Supabase.instance.client
          .from('mandal_videos')
          .delete()
          .eq('id', item.id!);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isGu ? 'વિડિઓ ડિલીટ થયો' : 'Video deleted'),
            backgroundColor: AppColors.successGreen,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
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
          _openAlbumCategory = null;
        }),
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          decoration: BoxDecoration(
            gradient: selected
                ? const LinearGradient(colors: AppColors.maroonRoyalGradient)
                : const LinearGradient(
                    colors: [Color(0xFFFFFFFF), Color(0xFFF6E9CC)],
                  ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected ? AppColors.goldBright : AppColors.goldBorder,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected ? AppColors.goldLight : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openVideo(_VideoItem item) async {
    final uri = Uri.parse(item.youtubeUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Widget _buildThumbnail(_VideoItem v, {double? width, double? height}) {
    final netThumb = v.youtubeThumbnailUrl;
    if (netThumb != null) {
      return Image.network(
        netThumb,
        width: width,
        height: height,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Image.asset(
          v.thumbnailAsset,
          width: width,
          height: height,
          fit: BoxFit.cover,
        ),
      );
    }
    return Image.asset(
      v.thumbnailAsset,
      width: width,
      height: height,
      fit: BoxFit.cover,
    );
  }

  Widget _buildAlbumsGrid(List<_VideoAlbum> albums, bool isGu) {
    if (albums.isEmpty) {
      return EmptyStateView(
        icon: Icons.video_library_outlined,
        message: isGu ? 'કોઈ વિડિઓ આલ્બમ મળ્યા નથી' : 'No video albums found',
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 88),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.84,
      ),
      itemCount: albums.length,
      itemBuilder: (context, index) {
        final album = albums[index];
        final cover = album.videos.first;
        return Animated3DEntrance(
          index: index,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              setState(() {
                _openAlbumKey = album.key;
                _openAlbumTitle = album.title;
                _openAlbumCategory = album.category;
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
                          child: _buildThumbnail(cover),
                        ),
                        Center(
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.goldLight,
                                width: 1.2,
                              ),
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 26,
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
                                  ? '${album.videos.length} વિડિઓ'
                                  : '${album.videos.length} videos',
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
                          _categoryLabel(album.category, isGu),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primaryMaroon,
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

  Widget _buildAlbumVideosList(
    _VideoAlbum album,
    bool isMainAdmin,
    bool isGu,
  ) {
    final videos = album.videos;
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
                      _openAlbumCategory = null;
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
                            ? '${videos.length} વિડિઓ • ${_categoryLabel(album.category, true)}'
                            : '${videos.length} videos • ${_categoryLabel(album.category, false)}',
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
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
            itemCount: videos.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final v = videos[index];
              return Animated3DEntrance(
                index: index,
                child: RoyalFiligreeCard(
                  glowColor: AppColors.primaryMaroon,
                  cornerLength: 13,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => _openVideo(v),
                    child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      children: [
                        Stack(
                          alignment: Alignment.center,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: _buildThumbnail(v, width: 120, height: 80),
                            ),
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.55),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.play_arrow,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                            Positioned(
                              right: 6,
                              bottom: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.75),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  v.duration,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TranslatedText(
                                v.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 6),
                              TranslatedText(
                                v.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(
                                Icons.share_outlined,
                                size: 20,
                                color: AppColors.primaryMaroon,
                              ),
                              onPressed: () =>
                                  Share.share('${v.title}\n${v.youtubeUrl}'),
                            ),
                            if (isMainAdmin && v.id != null)
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 20,
                                  color: AppColors.errorRed,
                                ),
                                onPressed: () => _deleteVideo(v, isGu),
                              ),
                          ],
                        ),
                      ],
                    ),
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

  Widget _buildContent(
    List<_VideoItem> items,
    bool isMainAdmin,
    bool isGu,
  ) {
    final albums = _buildAlbums(items, isGu);
    if (_openAlbumKey != null) {
      final matched = albums.where((a) => a.key == _openAlbumKey).toList();
      if (matched.isNotEmpty) {
        return _buildAlbumVideosList(matched.first, isMainAdmin, isGu);
      }
    }
    return _buildAlbumsGrid(albums, isGu);
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final isMainAdmin = user?.isMainAdmin == true;
    final isGu = AppLocalizations.of(context)?.localeName == 'gu';

    return PopScope(
      canPop: _openAlbumKey == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _openAlbumKey != null) {
          setState(() {
            _openAlbumKey = null;
            _openAlbumTitle = null;
            _openAlbumCategory = null;
          });
        }
      },
      child: Scaffold(
        floatingActionButton: isMainAdmin
            ? FloatingActionButton.extended(
                onPressed: _showAddVideoDialog,
                backgroundColor: AppColors.primaryMaroon,
                foregroundColor: AppColors.goldLight,
                icon: const Icon(Icons.video_call_outlined),
                label: Text(isGu ? 'વિડિઓ ઉમેરો' : 'Add Video'),
              )
            : null,
        body: RoyalBackgroundCanvas(
          child: Column(
            children: [
            CurvedMaroonHeader(
              title: isGu ? 'વિડિઓ આલ્બમ' : 'Video Albums',
            ),
            if (_openAlbumKey == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _pillTab('all', isGu ? 'બધા આલ્બમ' : 'All Albums'),
                      _pillTab('featured', isGu ? 'ખાસ' : 'Featured'),
                    ],
                  ),
                ),
              ),
            Expanded(
              child: SupabaseConfig.isConfigured
                  ? StreamBuilder<List<Map<String, dynamic>>>(
                      stream: resilientRealtimeStream(
                        () => Supabase.instance.client
                            .from('mandal_videos')
                            .stream(primaryKey: ['id'])
                            .order('created_at', ascending: false),
                        restFallback: () async {
                          final rows = await SupabaseConfig.runWithAuthRetry(
                            () => Supabase.instance.client
                                .from('mandal_videos')
                                .select()
                                .order('created_at', ascending: false),
                          );
                          return List<Map<String, dynamic>>.from(rows as List);
                        },
                      ),
                      builder: (context, snapshot) {
                        final remoteRows = snapshot.data ?? [];
                        final remoteVideos = remoteRows
                            .map(
                              (r) => _VideoItem(
                                id: r['id'] as String?,
                                title: r['title'] as String? ?? '',
                                category: 'featured',
                                duration: r['duration'] as String? ?? '10:00',
                                subtitle:
                                    r['subtitle'] as String? ?? 'Loyadham',
                                thumbnailAsset: 'assets/images/banner_2.jpg',
                                youtubeUrl: r['youtube_url'] as String? ?? '',
                              ),
                            )
                            .toList();
                        return _buildContent(
                          [...remoteVideos, ..._builtInVideos],
                          isMainAdmin,
                          isGu,
                        );
                      },
                    )
                  : _buildContent(_builtInVideos, isMainAdmin, isGu),
            ),
          ],
        ),
        ),
      ),
    );
  }
}
