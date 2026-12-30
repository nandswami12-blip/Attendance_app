import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Wraps the app root and displays a slim top banner whenever the device
/// loses internet connectivity, automatically hiding once online again.
class OfflineBannerOverlay extends StatefulWidget {
  final Widget child;

  const OfflineBannerOverlay({super.key, required this.child});

  @override
  State<OfflineBannerOverlay> createState() => _OfflineBannerOverlayState();
}

class _OfflineBannerOverlayState extends State<OfflineBannerOverlay>
    with WidgetsBindingObserver {
  bool _isOffline = false;
  Timer? _timer;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkNow();
    _timer = Timer.periodic(
      const Duration(seconds: 12),
      (_) => _checkNow(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkNow();
    }
  }

  Future<void> _checkNow() async {
    if (kIsWeb || _checking) return;
    _checking = true;
    var offline = false;
    try {
      final result = await InternetAddress.lookup('supabase.co')
          .timeout(const Duration(seconds: 3));
      offline = result.isEmpty || result.first.rawAddress.isEmpty;
    } catch (_) {
      offline = true;
    } finally {
      _checking = false;
    }
    if (mounted && offline != _isOffline) {
      setState(() => _isOffline = offline);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isGu = Localizations.maybeLocaleOf(context)?.languageCode == 'gu';
    return Column(
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          child: _isOffline
              ? Material(
                  color: const Color(0xFFB71C1C),
                  child: SafeArea(
                    bottom: false,
                    child: InkWell(
                      onTap: _checkNow,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.wifi_off_rounded,
                              color: Colors.white,
                              size: 15,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                isGu
                                    ? 'ઇન્ટરનેટ બંધ છે — ઓફલાઇન મોડ (તપાસવા ટેપ કરો)'
                                    : 'No Internet — Offline Mode (Tap to retry)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        Expanded(child: widget.child),
      ],
    );
  }
}
