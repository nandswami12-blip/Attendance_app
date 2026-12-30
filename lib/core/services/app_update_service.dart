import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config/supabase_config.dart';
import '../constants/app_colors.dart';
import '../utils/app_error_formatter.dart';

class AppUpdateService {
  AppUpdateService._();

  static const String currentVersion = '1.0.1';
  static const int currentBuild = 2;

  static bool _autoCheckedThisSession = false;

  /// Silently checks once per app session and prompts only if a newer build exists.
  static Future<void> checkOnce(BuildContext context) async {
    if (_autoCheckedThisSession) return;
    _autoCheckedThisSession = true;
    await checkAndPrompt(context, manual: false);
  }

  static Future<void> checkAndPrompt(
    BuildContext context, {
    required bool manual,
  }) async {
    if (kIsWeb || !SupabaseConfig.isConfigured) return;
    try {
      final row = await Supabase.instance.client
          .from('app_config')
          .select('value')
          .eq('key', 'android_version')
          .maybeSingle();

      if (row == null || row['value'] == null) {
        if (manual && context.mounted) {
          final isGu = AppLocalizations.of(context)?.localeName == 'gu';
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isGu
                    ? 'તમારી એપ અપ-ટુ-ડેટ છે (v$currentVersion).'
                    : 'Your app is up to date (v$currentVersion).',
              ),
              backgroundColor: AppColors.successGreen,
            ),
          );
        }
        return;
      }

      final val = Map<String, dynamic>.from(row['value'] as Map);
      final remoteVersion = val['version'] as String? ?? currentVersion;
      final remoteBuild = (val['build'] as num?)?.toInt() ?? currentBuild;
      final apkUrl = (val['apk_url'] as String? ?? '').trim();
      final notes = (val['notes'] as String? ?? '').trim();
      final forceUpdate = val['force_update'] as bool? ?? false;

      if (!context.mounted) return;
      final isGu = AppLocalizations.of(context)?.localeName == 'gu';

      if (remoteBuild <= currentBuild) {
        if (manual) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isGu
                    ? 'તમારી એપ લેટેસ્ટ વર્ઝન પર છે (v$currentVersion).'
                    : 'You are on the latest version (v$currentVersion).',
              ),
              backgroundColor: AppColors.successGreen,
            ),
          );
        }
        return;
      }

      await showDialog<void>(
        context: context,
        barrierDismissible: !forceUpdate,
        builder: (ctx) => _InAppUpdateDialog(
          isGu: isGu,
          remoteVersion: remoteVersion,
          remoteBuild: remoteBuild,
          notes: notes,
          apkUrl: apkUrl,
          forceUpdate: forceUpdate,
        ),
      );
    } catch (_) {
      if (manual && context.mounted) {
        final isGu = AppLocalizations.of(context)?.localeName == 'gu';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isGu
                  ? 'અપડેટ ચેક કરવામાં મુશ્કેલી આવી. ઇન્ટરનેટ તપાસો.'
                  : 'Could not check for updates right now.',
            ),
            backgroundColor: AppColors.warningOrange,
          ),
        );
      }
    }
  }

  /// Main Admin UI to publish APK update link/version into Supabase app_config.
  static Future<void> showPublishUpdateDialog(BuildContext context) async {
    if (!SupabaseConfig.isConfigured) return;
    final isGu = AppLocalizations.of(context)?.localeName == 'gu';

    var initVersion = currentVersion;
    var initBuild = currentBuild + 1;
    var initApkUrl = '';
    var initNotes = '';
    var initForce = false;

    try {
      final row = await Supabase.instance.client
          .from('app_config')
          .select('value')
          .eq('key', 'android_version')
          .maybeSingle();
      if (row != null && row['value'] != null) {
        final val = Map<String, dynamic>.from(row['value'] as Map);
        initVersion = val['version'] as String? ?? initVersion;
        initBuild = ((val['build'] as num?)?.toInt() ?? currentBuild) + 1;
        initApkUrl = val['apk_url'] as String? ?? '';
        initNotes = val['notes'] as String? ?? '';
        initForce = val['force_update'] as bool? ?? false;
      }
    } catch (_) {}

    if (!context.mounted) return;
    final versionCtrl = TextEditingController(text: initVersion);
    final buildCtrl = TextEditingController(text: '$initBuild');
    final urlCtrl = TextEditingController(text: initApkUrl);
    final notesCtrl = TextEditingController(text: initNotes);
    final formKey = GlobalKey<FormState>();
    var forceUpdate = initForce;
    var saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            isGu ? 'એપ અપડેટ જાહેર કરો (Admin)' : 'Publish App Update',
          ),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: versionCtrl,
                    decoration: InputDecoration(
                      labelText: isGu ? 'વર્ઝન (દા.ત. 1.1.0)' : 'Version',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: buildCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: isGu
                          ? 'બિલ્ડ નંબર (વર્તમાન: $currentBuild)'
                          : 'Build Number (Current: $currentBuild)',
                    ),
                    validator: (v) {
                      final n = int.tryParse((v ?? '').trim());
                      return (n == null || n < 1) ? 'Invalid number' : null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: urlCtrl,
                    decoration: InputDecoration(
                      labelText: isGu
                          ? 'નવી APK ડાઉનલોડ લિંક (Drive/Direct)'
                          : 'APK Download URL',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText:
                          isGu ? 'નવા સુધારાની નોંધ' : 'Release Notes',
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: forceUpdate,
                    onChanged: (v) =>
                        setDialogState(() => forceUpdate = v ?? false),
                    title: Text(
                      isGu ? 'ફરજિયાત અપડેટ' : 'Force Update',
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(ctx).pop(),
              child: Text(isGu ? 'રદ કરો' : 'Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() => saving = true);
                      try {
                        await Supabase.instance.client.rpc(
                          'set_app_update_info',
                          params: {
                            'p_version': versionCtrl.text.trim(),
                            'p_build': int.parse(buildCtrl.text.trim()),
                            'p_apk_url': urlCtrl.text.trim(),
                            'p_notes': notesCtrl.text.trim(),
                            'p_force': forceUpdate,
                          },
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                isGu
                                    ? 'અપડેટ માહિતી સફળતાપૂર્વક સેટ થઈ ગઈ!'
                                    : 'Update notice published!',
                              ),
                              backgroundColor: AppColors.successGreen,
                            ),
                          );
                        }
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (context.mounted) {
                          final isGu =
                              Localizations.localeOf(context).languageCode ==
                                  'gu';
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                AppErrorFormatter.format(e, isGu: isGu),
                              ),
                              backgroundColor: AppColors.errorRed,
                            ),
                          );
                        }
                      }
                    },
              child: Text(isGu ? 'સેવ કરો' : 'Publish'),
            ),
          ],
        ),
      ),
    );
  }
}

class _InAppUpdateDialog extends StatefulWidget {
  final bool isGu;
  final String remoteVersion;
  final int remoteBuild;
  final String notes;
  final String apkUrl;
  final bool forceUpdate;

  const _InAppUpdateDialog({
    required this.isGu,
    required this.remoteVersion,
    required this.remoteBuild,
    required this.notes,
    required this.apkUrl,
    required this.forceUpdate,
  });

  @override
  State<_InAppUpdateDialog> createState() => _InAppUpdateDialogState();
}

class _InAppUpdateDialogState extends State<_InAppUpdateDialog> {
  static const MethodChannel _updaterChannel =
      MethodChannel('mandal/app_updater');

  bool _downloading = false;
  double? _progress;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _statusText;
  String? _errorText;
  String? _downloadedApkPath;
  http.Client? _httpClient;

  @override
  void dispose() {
    _httpClient?.close();
    super.dispose();
  }

  String _normalizeDownloadUrl(String raw) {
    final trimmed = raw.trim();
    final driveFileMatch =
        RegExp(r'drive\.google\.com/file/d/([a-zA-Z0-9_-]+)')
            .firstMatch(trimmed);
    if (driveFileMatch != null) {
      final id = driveFileMatch.group(1)!;
      return 'https://drive.google.com/uc?export=download&confirm=t&id=$id';
    }
    final driveOpenMatch =
        RegExp(r'drive\.google\.com/(?:open|uc)\?[^#]*[?&]id=([a-zA-Z0-9_-]+)')
            .firstMatch(trimmed);
    if (driveOpenMatch != null) {
      final id = driveOpenMatch.group(1)!;
      return 'https://drive.google.com/uc?export=download&confirm=t&id=$id';
    }
    return trimmed;
  }

  String _formatMb(int bytes) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _installLocalApk(String path) async {
    if (kIsWeb || !Platform.isAndroid) {
      await _openExternalFallback();
      return;
    }
    final status = await _updaterChannel.invokeMethod<String>(
      'installApk',
      {'path': path},
    );
    if (!mounted) return;
    if (status == 'needs_permission') {
      setState(() {
        _downloading = false;
        _statusText = widget.isGu
            ? 'સેટિંગ્સમાં "Allow from this source" ચાલુ કરો, પછી ફરી "ઇન્સ્ટોલ કરો" દબાવો.'
            : 'Enable "Allow from this source" in Settings, then tap Install again.';
      });
    } else if (status == 'started') {
      setState(() {
        _downloading = false;
        _statusText = widget.isGu
            ? 'ઇન્સ્ટોલર ખૂલી ગયું છે — કૃપા કરીને Install દબાવો.'
            : 'Installer opened — please tap Install.';
      });
    } else {
      setState(() {
        _downloading = false;
        _errorText = widget.isGu
            ? 'ઇન્સ્ટોલર ખોલી શકાયું નહીં. બ્રાઉઝરથી ડાઉનલોડ કરવાનો પ્રયાસ થાય છે...'
            : 'Could not open installer. Opening browser download...';
      });
      await _openExternalFallback();
    }
  }

  Future<void> _openExternalFallback() async {
    final uri = Uri.tryParse(widget.apkUrl);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _startUpdate() async {
    if (_downloading) return;

    if (_downloadedApkPath != null && File(_downloadedApkPath!).existsSync()) {
      setState(() {
        _downloading = true;
        _errorText = null;
        _statusText = widget.isGu
            ? 'એપ ઇન્સ્ટોલ થઈ રહી છે...'
            : 'Launching installer...';
      });
      await _installLocalApk(_downloadedApkPath!);
      return;
    }

    setState(() {
      _downloading = true;
      _progress = null;
      _receivedBytes = 0;
      _totalBytes = 0;
      _errorText = null;
      _statusText = widget.isGu
          ? 'અપડેટ ડાઉનલોડ થઈ રહ્યું છે...'
          : 'Downloading update...';
    });

    IOSink? sink;
    try {
      final downloadUrl = _normalizeDownloadUrl(widget.apkUrl);
      final uri = Uri.tryParse(downloadUrl);
      if (uri == null || !uri.hasScheme) {
        throw Exception('Invalid APK URL');
      }

      _httpClient?.close();
      _httpClient = http.Client();
      final request = http.Request('GET', uri);
      final response = await _httpClient!.send(request);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('HTTP ${response.statusCode}');
      }

      final contentType = (response.headers['content-type'] ?? '').toLowerCase();
      if (contentType.contains('text/html')) {
        throw Exception('HTML_RESPONSE');
      }

      final tempDir = await getTemporaryDirectory();
      final apkFile = File('${tempDir.path}/mandal_update.apk');
      if (apkFile.existsSync()) {
        apkFile.deleteSync();
      }
      sink = apkFile.openWrite();

      final total = response.contentLength ?? 0;
      var received = 0;
      var lastUiUpdate = DateTime.now();

      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastUiUpdate).inMilliseconds >= 100 ||
            (total > 0 && received >= total)) {
          lastUiUpdate = now;
          if (!mounted) {
            await sink.close();
            return;
          }
          setState(() {
            _receivedBytes = received;
            _totalBytes = total;
            _progress = total > 0 ? (received / total).clamp(0.0, 1.0) : null;
          });
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      if (received < 100 * 1024) {
        throw Exception('INVALID_APK_SIZE');
      }

      _downloadedApkPath = apkFile.path;
      if (!mounted) return;
      setState(() {
        _progress = 1.0;
        _statusText = widget.isGu
            ? 'ડાઉનલોડ પૂર્ણ! ઇન્સ્ટોલર ખૂલી રહ્યું છે...'
            : 'Download complete! Opening installer...';
      });
      await _installLocalApk(apkFile.path);
    } catch (e) {
      try {
        await sink?.close();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _progress = null;
        _statusText = null;
        _errorText = widget.isGu
            ? 'સીધું ડાઉનલોડ નિષ્ફળ ગયું. બ્રાઉઝરથી ડાઉનલોડ ખોલવામાં આવી રહ્યું છે...'
            : 'Direct download failed. Opening browser download...';
      });
      await _openExternalFallback();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isGu = widget.isGu;
    final hasApk = widget.apkUrl.isNotEmpty;
    final hasDownloadedFile =
        _downloadedApkPath != null && File(_downloadedApkPath!).existsSync();
    final percentText = _progress != null
        ? '${(_progress! * 100).toStringAsFixed(0)}%'
        : (_receivedBytes > 0 ? _formatMb(_receivedBytes) : '');

    return PopScope(
      canPop: !widget.forceUpdate && !_downloading,
      child: AlertDialog(
        title: Row(
          children: [
            const Icon(
              Icons.system_update_rounded,
              color: AppColors.primaryMaroon,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isGu ? 'નવી એપ અપડેટ ઉપલબ્ધ છે' : 'New App Update Available',
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isGu
                  ? 'વર્ઝન ${widget.remoteVersion} (Build ${widget.remoteBuild}) ઉપલબ્ધ છે. તમારું વર્ઝન: v${AppUpdateService.currentVersion}.'
                  : 'Version ${widget.remoteVersion} (Build ${widget.remoteBuild}) is available. Your version: v${AppUpdateService.currentVersion}.',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (widget.notes.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                widget.notes,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            if (!hasApk) ...[
              const SizedBox(height: 10),
              Text(
                isGu
                    ? 'નવું APK મેળવવા માટે મંડળના મુખ્ય એડમિનનો સંપર્ક કરો.'
                    : 'Contact Mandal Main Admin to get the latest APK file.',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.primaryMaroon,
                ),
              ),
            ],
            if (_downloading || _statusText != null) ...[
              const SizedBox(height: 14),
              LinearProgressIndicator(
                value: _downloading ? _progress : (_progress ?? 1.0),
                minHeight: 7,
                borderRadius: BorderRadius.circular(6),
                color: AppColors.primaryMaroon,
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      _statusText ?? '',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (percentText.isNotEmpty)
                    Text(
                      _totalBytes > 0
                          ? '$percentText (${_formatMb(_receivedBytes)}/${_formatMb(_totalBytes)})'
                          : percentText,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryMaroon,
                      ),
                    ),
                ],
              ),
            ],
            if (_errorText != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorText!,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.errorRed,
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (!widget.forceUpdate && !_downloading)
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(isGu ? 'પછી' : 'Later'),
            ),
          if (hasApk)
            ElevatedButton.icon(
              onPressed: _downloading ? null : _startUpdate,
              icon: Icon(
                hasDownloadedFile
                    ? Icons.install_mobile_rounded
                    : Icons.system_update_alt_rounded,
                size: 18,
              ),
              label: Text(
                _downloading
                    ? (isGu ? 'ડાઉનલોડ ચાલુ...' : 'Downloading...')
                    : hasDownloadedFile
                        ? (isGu ? 'ઇન્સ્ટોલ કરો' : 'Install Now')
                        : (isGu ? 'અપડેટ કરો' : 'Update Now'),
              ),
            ),
        ],
      ),
    );
  }
}
