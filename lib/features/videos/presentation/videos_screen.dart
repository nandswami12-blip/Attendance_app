import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../auth/presentation/auth_controller.dart';

class _VideoItem {
  final String title;
  final String category; // 'featured' | 'kirtan' | 'katha'
  final String duration;
  final String subtitle;
  final String thumbnailAsset;
  final String youtubeUrl;

  const _VideoItem({
    required this.title,
    required this.category,
    required this.duration,
    required this.subtitle,
    required this.thumbnailAsset,
    required this.youtubeUrl,
  });
}

class VideosScreen extends ConsumerStatefulWidget {
  const VideosScreen({super.key});

  @override
  ConsumerState<VideosScreen> createState() => _VideosScreenState();
}

class _VideosScreenState extends ConsumerState<VideosScreen> {
  String _selectedTab = 'featured';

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
      title: 'Aashirvaad & Mandal Darshan',
      category: 'katha',
      duration: '12:20',
      subtitle: 'Loyadham • Katha',
      thumbnailAsset: 'assets/images/banner_1.jpg',
      youtubeUrl:
          'https://www.youtube.com/results?search_query=Loyadham+Katha',
    ),
    _VideoItem(
      title: 'Kirtan - Jay Swaminarayan',
      category: 'kirtan',
      duration: '08:45',
      subtitle: 'Loyadham • Kirtan Bhakti',
      thumbnailAsset: 'assets/images/splash_screen.jpg',
      youtubeUrl:
          'https://www.youtube.com/results?search_query=Swaminarayan+Kirtan+Loyadham',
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

  Future<void> _showAddVideoDialog() async {
    final formKey = GlobalKey<FormState>();
    final titleCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final durationCtrl = TextEditingController(text: '10:00');
    String category = 'featured';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Mandal Video'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(labelText: 'Video Title'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: urlCtrl,
                    decoration: const InputDecoration(labelText: 'YouTube URL'),
                    validator: (v) =>
                        (v == null || !v.contains('http')) ? 'Valid URL' : null,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: durationCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Duration'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: category,
                          decoration:
                              const InputDecoration(labelText: 'Category'),
                          items: const [
                            DropdownMenuItem(
                                value: 'featured', child: Text('Featured')),
                            DropdownMenuItem(
                                value: 'kirtan', child: Text('Kirtan')),
                            DropdownMenuItem(
                                value: 'katha', child: Text('Katha')),
                          ],
                          onChanged: (v) {
                            if (v != null) setDialogState(() => category = v);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.of(ctx).pop(true);
                }
              },
              style: ElevatedButton.styleFrom(minimumSize: const Size(90, 40)),
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      final client = Supabase.instance.client;
      await client.from('mandal_videos').insert({
        'title': titleCtrl.text.trim(),
        'category': category,
        'duration': durationCtrl.text.trim(),
        'subtitle': 'Loyadham • ${category.toUpperCase()}',
        'youtube_url': urlCtrl.text.trim(),
        'created_by': client.auth.currentUser?.id,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Video added')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed: $e')),
        );
      }
    }
  }

  Widget _pillTab(String key, String label) {
    final selected = _selectedTab == key;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: () => setState(() => _selectedTab = key),
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? AppColors.primaryMaroon : AppColors.surfaceWhite,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected ? AppColors.primaryMaroon : AppColors.goldBorder,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : AppColors.textPrimary,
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

  Widget _buildList(List<_VideoItem> items) {
    final filtered = _selectedTab == 'featured'
        ? items
        : items.where((v) => v.category == _selectedTab).toList();

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 88),
      itemCount: filtered.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final v = filtered[index];
        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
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
                        child: Image.asset(
                          v.thumbnailAsset,
                          width: 120,
                          height: 80,
                          fit: BoxFit.cover,
                        ),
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
                        Text(
                          v.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          v.subtitle,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.share_outlined,
                        size: 20, color: AppColors.primaryMaroon),
                    onPressed: () =>
                        Share.share('${v.title}\n${v.youtubeUrl}'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentAppUserProvider).valueOrNull;
    final isMainAdmin = user?.isMainAdmin == true;

    return Scaffold(
      floatingActionButton: isMainAdmin
          ? FloatingActionButton.extended(
              onPressed: _showAddVideoDialog,
              backgroundColor: AppColors.primaryMaroon,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.video_call_outlined),
              label: const Text('Add Video'),
            )
          : null,
      body: Column(
        children: [
          const CurvedMaroonHeader(title: 'Videos'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                _pillTab('featured', 'Featured'),
                _pillTab('kirtan', 'Kirtan'),
                _pillTab('katha', 'Katha'),
              ],
            ),
          ),
          Expanded(
            child: SupabaseConfig.isConfigured
                ? StreamBuilder<List<Map<String, dynamic>>>(
                    stream: Supabase.instance.client
                        .from('mandal_videos')
                        .stream(primaryKey: ['id'])
                        .order('created_at', ascending: false),
                    builder: (context, snapshot) {
                      final remoteRows = snapshot.data ?? [];
                      final remoteVideos = remoteRows
                          .map(
                            (r) => _VideoItem(
                              title: r['title'] as String? ?? '',
                              category: r['category'] as String? ?? 'featured',
                              duration: r['duration'] as String? ?? '10:00',
                              subtitle:
                                  r['subtitle'] as String? ?? 'Loyadham',
                              thumbnailAsset: 'assets/images/banner_2.jpg',
                              youtubeUrl: r['youtube_url'] as String? ?? '',
                            ),
                          )
                          .toList();
                      return _buildList([...remoteVideos, ..._builtInVideos]);
                    },
                  )
                : _buildList(_builtInVideos),
          ),
        ],
      ),
    );
  }
}
