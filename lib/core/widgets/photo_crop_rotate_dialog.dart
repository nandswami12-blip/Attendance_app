import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../constants/app_colors.dart';

/// Auto-fixes EXIF orientation & centers on detected face, then lets the user
/// preview, rotate 90°, zoom/pan inside a circular frame before saving.
class ProfilePhotoProcessor {
  ProfilePhotoProcessor._();

  static const MethodChannel _channel = MethodChannel('mandal/photo_processor');

  static Future<Uint8List?> prepare(
    BuildContext context,
    Uint8List rawBytes, {
    required bool isGu,
  }) async {
    Uint8List processed = rawBytes;
    try {
      final res = await _channel.invokeMethod<Uint8List>(
        'processProfilePhoto',
        {'bytes': rawBytes},
      );
      if (res != null && res.isNotEmpty) {
        processed = res;
      }
    } catch (_) {
      // Fallback to raw bytes if platform channel unavailable
    }

    if (!context.mounted) return null;
    return showDialog<Uint8List>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _PhotoCropRotateDialog(
        initialBytes: processed,
        isGu: isGu,
      ),
    );
  }
}

class _PhotoCropRotateDialog extends StatefulWidget {
  final Uint8List initialBytes;
  final bool isGu;

  const _PhotoCropRotateDialog({
    required this.initialBytes,
    required this.isGu,
  });

  @override
  State<_PhotoCropRotateDialog> createState() => _PhotoCropRotateDialogState();
}

class _PhotoCropRotateDialogState extends State<_PhotoCropRotateDialog> {
  final GlobalKey _cropKey = GlobalKey();
  int _quarterTurns = 0;
  bool _saving = false;

  Future<void> _exportCropped() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final boundary =
          _cropKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) Navigator.pop(context, widget.initialBytes);
        return;
      }
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = byteData?.buffer.asUint8List();
      if (mounted) {
        Navigator.pop(context, bytes ?? widget.initialBytes);
      }
    } catch (_) {
      if (mounted) Navigator.pop(context, widget.initialBytes);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isGu = widget.isGu;
    return Dialog(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isGu ? 'ફેસ ફોટો સેટ કરો' : 'Adjust Face Photo',
              style: const TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.bold,
                color: AppColors.primaryMaroon,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isGu
                  ? 'આંગળીથી ઝૂમ/ખસેડો અથવા 90° ફેરવો'
                  : 'Pinch to zoom, drag to center face, or rotate 90°',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 14),
            Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.goldBright, width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 12,
                  ),
                ],
              ),
              child: ClipOval(
                child: RepaintBoundary(
                  key: _cropKey,
                  child: Container(
                    color: Colors.black,
                    child: InteractiveViewer(
                      minScale: 0.8,
                      maxScale: 3.5,
                      boundaryMargin: const EdgeInsets.all(60),
                      child: RotatedBox(
                        quarterTurns: _quarterTurns,
                        child: Image.memory(
                          widget.initialBytes,
                          width: 240,
                          height: 240,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _saving
                  ? null
                  : () => setState(() => _quarterTurns = (_quarterTurns + 1) % 4),
              icon: const Icon(Icons.rotate_right_rounded),
              label: Text(isGu ? '90° ફેરવો' : 'Rotate 90°'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed:
                        _saving ? null : () => Navigator.pop(context, null),
                    child: Text(isGu ? 'રદ કરો' : 'Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _saving ? null : _exportCropped,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryMaroon,
                      foregroundColor: AppColors.goldLight,
                    ),
                    child: Text(
                      _saving
                          ? (isGu ? 'સેવ...' : 'Saving...')
                          : (isGu ? 'સેવ કરો' : 'Save Photo'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
