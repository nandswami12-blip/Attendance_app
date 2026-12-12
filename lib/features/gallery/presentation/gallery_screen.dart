import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../auth/presentation/auth_controller.dart';

class _GalleryItem {
  final String? assetPath;
  final String? networkUrl;
  final String title;
  final String category; // 'photos' | 'events'

  const _GalleryItem({
    this.assetPath,
    this.networkUrl,
    required this.title,
    required this.category,
  });
}

class GalleryScreen extends ConsumerStatefulWidget {
  final bool showBackButton;
  const GalleryScreen({super.key, this.showBackButton = true});

  @override
  ConsumerState<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends ConsumerState<GalleryScreen> {
  String _selectedTab = 'all';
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

  Future<void> _uploadPhoto() async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1400,
      imageQuality: 85,
    );
    if (xFile == null || !mounted) return;

    final titleCtrl = TextEditingController();
    String category = 'photos';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Add Gallery Photo'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Photo Title'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: const [
                  DropdownMenuItem(value: 'photos', child: Text('Photos')),
                  DropdownMenuItem(value: 'events', child: Text('Events')),
                ],
                onChanged: (v) {
                  if (v != null) setDialogState(() => category = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(minimumSize: const Size(90, 40)),
              child: const Text('Upload'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isUploading = true);
    try {
      final bytes = await xFile.readAsBytes();
      final fileName = 'gallery_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final path = 'gallery/$fileName';
      final client = Supabase.instance.client;

      await client.storage.from('member-photos').uploadBinary(
            path,
            bytes,
            fileOptions:
                const FileOptions(upsert: true, contentType: 'image/jpeg'),
          );
      final url = client.storage.from('member-photos').getPublicUrl(path);

      await client.from('gallery_photos').insert({
        'title': titleCtrl.text.trim().isEmpty
            ? 'Mandal Photo'
            : titleCtrl.text.trim(),
        'category': category,
        'image_url': url,
        'created_by': client.auth.currentUser?.id,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Photo uploaded to Gallery')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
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

  void _openFullScreen(_GalleryItem item) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: item.networkUrl != null
                    ? Image.network(item.networkUrl!, fit: BoxFit.contain)
                    : Image.asset(item.assetPath!, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.share, color: Colors.white),
                    onPressed: () {
                      final text = item.networkUrl != null
                          ? '${item.title}\n${item.networkUrl}'
                          : 'NAND KISHOR MANDAL LOYADHAM — ${item.title}';
                      Share.share(text);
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

  Widget _buildGrid(List<_GalleryItem> items) {
    final filtered = _selectedTab == 'all'
        ? items
        : items.where((i) => i.category == _selectedTab).toList();

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 88),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.92,
      ),
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final item = filtered[index];
        return InkWell(
          onTap: () => _openFullScreen(item),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.surfaceWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.goldBorder.withValues(alpha: 0.85),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primaryDarkMaroon.withValues(alpha: 0.06),
                  blurRadius: 6,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: item.networkUrl != null
                      ? Image.network(item.networkUrl!, fit: BoxFit.cover)
                      : Image.asset(item.assetPath!, fit: BoxFit.cover),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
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
              onPressed: _isUploading ? null : _uploadPhoto,
              backgroundColor: AppColors.primaryMaroon,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text('Add Photo'),
            )
          : null,
      body: Column(
        children: [
          CurvedMaroonHeader(
            title: 'Gallery',
            leading: widget.showBackButton ? null : const SizedBox(width: 40),
          ),
          if (_isUploading)
            const LinearProgressIndicator(
              color: AppColors.accentGold,
              minHeight: 3,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                _pillTab('all', 'All'),
                _pillTab('photos', 'Photos'),
                _pillTab('events', 'Events'),
              ],
            ),
          ),
          Expanded(
            child: SupabaseConfig.isConfigured
                ? StreamBuilder<List<Map<String, dynamic>>>(
                    stream: Supabase.instance.client
                        .from('gallery_photos')
                        .stream(primaryKey: ['id'])
                        .order('created_at', ascending: false),
                    builder: (context, snapshot) {
                      final remoteRows = snapshot.data ?? [];
                      final remoteItems = remoteRows
                          .map(
                            (r) => _GalleryItem(
                              networkUrl: r['image_url'] as String?,
                              title: r['title'] as String? ?? 'Mandal Photo',
                              category: r['category'] as String? ?? 'photos',
                            ),
                          )
                          .toList();
                      return _buildGrid([...remoteItems, ..._builtInItems]);
                    },
                  )
                : _buildGrid(_builtInItems),
          ),
        ],
      ),
    );
  }
}
