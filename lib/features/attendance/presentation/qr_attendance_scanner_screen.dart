import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/widgets/app_ui.dart';
import '../../events/data/event_repository.dart';
import '../../events/domain/event_model.dart';
import '../../members/domain/member_model.dart';
import '../../reports/data/report_service.dart';
import '../data/attendance_repository.dart';

enum QrScannerMode {
  memberSelfCheckIn,
  adminScanMemberIds,
}

class QrAttendanceScannerScreen extends ConsumerStatefulWidget {
  final QrScannerMode mode;
  final String? eventName;
  final List<Member>? eligibleMembers;
  final String? Function(String memberId)? onAdminMemberScanned;

  const QrAttendanceScannerScreen({
    super.key,
    this.mode = QrScannerMode.memberSelfCheckIn,
    this.eventName,
    this.eligibleMembers,
    this.onAdminMemberScanned,
  });

  @override
  ConsumerState<QrAttendanceScannerScreen> createState() =>
      _QrAttendanceScannerScreenState();
}

class _QrAttendanceScannerScreenState
    extends ConsumerState<QrAttendanceScannerScreen> {
  late MobileScannerController _scannerCtrl = _createController();
  int _scannerRebuildKey = 0;

  static MobileScannerController _createController() {
    return MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
    );
  }

  bool _processing = false;
  bool _torchOn = false;
  String? _lastScannedCode;
  DateTime? _lastScannedAt;
  String? _statusBanner;
  bool _statusIsError = false;
  final List<String> _scannedInSession = [];

  void _retryScanner() {
    final old = _scannerCtrl;
    setState(() {
      _scannerCtrl = _createController();
      _scannerRebuildKey++;
    });
    old.dispose();
  }

  Future<void> _scanFromGallery(bool isGu) async {
    try {
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (picked == null || !mounted) return;
      final capture = await _scannerCtrl.analyzeImage(picked.path);
      if (capture == null || capture.barcodes.isEmpty) {
        if (!mounted) return;
        setState(() {
          _statusIsError = true;
          _statusBanner = isGu
              ? 'આ ફોટામાં કોઈ QR કોડ મળ્યો નથી.'
              : 'No QR code found in this image.';
        });
        return;
      }
      await _onDetect(capture, isGu);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusBanner = _readableError(e, isGu);
      });
    }
  }

  @override
  void dispose() {
    _scannerCtrl.dispose();
    super.dispose();
  }

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  String? _extractEventId(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('NKM-EVENT:')) {
      final id = trimmed.substring('NKM-EVENT:'.length).split(':').first.trim();
      return _uuidPattern.hasMatch(id) ? id : null;
    }
    if (_uuidPattern.hasMatch(trimmed)) {
      return trimmed;
    }
    return null;
  }

  String? _extractMemberId(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('NKM-MEMBER:')) {
      final parts = trimmed.split(':');
      if (parts.length >= 2) {
        final id = parts[1].trim();
        return _uuidPattern.hasMatch(id) ? id : null;
      }
    }
    return null;
  }

  DateTime? _parseEventTime(String dateStr, String timeStr) {
    final dt = DateTime.tryParse(dateStr.trim());
    if (dt == null) return null;
    final m = RegExp(
      r'^(\d{1,2}):(\d{2})\s*(AM|PM)?$',
      caseSensitive: false,
    ).firstMatch(timeStr.trim());
    if (m == null) return null;
    var h = int.tryParse(m.group(1)!) ?? 0;
    final min = int.tryParse(m.group(2)!) ?? 0;
    final period = m.group(3)?.toUpperCase();
    if (period == 'PM' && h < 12) h += 12;
    if (period == 'AM' && h == 12) h = 0;
    return DateTime(dt.year, dt.month, dt.day, h, min);
  }

  String _readableError(Object e, bool isGu) {
    final raw = e.toString();
    if (raw.contains('Event is cancelled')) {
      return isGu ? 'આ કાર્યક્રમ રદ કરવામાં આવ્યો છે.' : 'This event is cancelled.';
    }
    if (raw.contains('already completed')) {
      return isGu
          ? 'આ કાર્યક્રમની હાજરી પૂર્ણ થઈ ગઈ છે.'
          : 'Attendance for this event is already completed.';
    }
    if (raw.contains('belongs to Vibhag')) {
      return isGu
          ? 'આ કાર્યક્રમ બીજા વિભાગનો છે.'
          : 'This event belongs to another Vibhag.';
    }
    if (raw.contains('No member profile')) {
      return isGu
          ? 'તમારા એકાઉન્ટ સાથે સભ્ય પ્રોફાઇલ લિંક નથી.'
          : 'No member profile is linked to this account.';
    }
    return raw.replaceFirst('Exception: ', '');
  }

  Future<void> _onDetect(BarcodeCapture capture, bool isGu) async {
    if (_processing) return;
    final code = capture.barcodes
        .map((b) => b.rawValue)
        .whereType<String>()
        .firstWhere((v) => v.trim().isNotEmpty, orElse: () => '');
    if (code.isEmpty) return;

    final now = DateTime.now();
    if (_lastScannedCode == code &&
        _lastScannedAt != null &&
        now.difference(_lastScannedAt!).inSeconds < 3) {
      return;
    }

    _lastScannedCode = code;
    _lastScannedAt = now;

    if (widget.mode == QrScannerMode.adminScanMemberIds) {
      await _handleAdminScan(code, isGu);
    } else {
      await _handleMemberSelfScan(code, isGu);
    }
  }

  Future<void> _handleAdminScan(String code, bool isGu) async {
    final memberId = _extractMemberId(code);
    if (memberId == null) {
      setState(() {
        _statusBanner = isGu
            ? 'માન્ય સભ્ય ID QR કોડ સ્કેન કરો'
            : 'Please scan a valid Member ID QR code';
        _statusIsError = true;
      });
      return;
    }

    HapticFeedback.mediumImpact();
    final msg = widget.onAdminMemberScanned?.call(memberId);
    setState(() {
      if (msg != null) {
        _statusBanner = msg;
        _statusIsError = msg.startsWith('!');
        if (!_statusIsError && !_scannedInSession.contains(memberId)) {
          _scannedInSession.add(memberId);
        }
      }
    });
  }

  Future<void> _handleMemberSelfScan(String code, bool isGu) async {
    if (code.trim().startsWith('NKM-MEMBER:')) {
      setState(() {
        _statusBanner = isGu
            ? 'આ સભ્ય ID કાર્ડ છે — એડમિન સ્ક્રીન પરનો ઇવેન્ટ QR સ્કેન કરો.'
            : 'This is a Member ID card — scan the Event QR on Admin screen.';
        _statusIsError = true;
      });
      return;
    }

    final eventId = _extractEventId(code);
    if (eventId == null) {
      setState(() {
        _statusBanner = isGu
            ? 'આ માન્ય કાર્યક્રમ QR કોડ નથી.'
            : 'Not a valid Event QR code.';
        _statusIsError = true;
      });
      return;
    }

    // Time-window validation: prevent scanning old event QR codes from home
    final allEvents = ref.read(eventsStreamProvider).valueOrNull ?? const [];
    final matchedEvent =
        allEvents.where((e) => e.id == eventId).firstOrNull;
    if (matchedEvent != null) {
      if (matchedEvent.status == EventStatus.cancelled) {
        setState(() {
          _statusBanner = isGu
              ? 'આ કાર્યક્રમ રદ કરવામાં આવ્યો છે.'
              : 'This event has been cancelled.';
          _statusIsError = true;
        });
        return;
      }
      final now = DateTime.now();
      final todayStr =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      if (matchedEvent.date.trim() != todayStr) {
        setState(() {
          _statusBanner = isGu
              ? 'આ QR કોડ ફક્ત કાર્યક્રમની તારીખે (${matchedEvent.date}) જ માન્ય રહેશે.'
              : 'This QR code is only valid on the event date (${matchedEvent.date}).';
          _statusIsError = true;
        });
        return;
      }
      final parsedTime = _parseEventTime(matchedEvent.date, matchedEvent.time);
      if (parsedTime != null) {
        final windowStart = parsedTime.subtract(const Duration(hours: 2));
        final windowEnd = parsedTime.add(const Duration(hours: 4));
        if (now.isBefore(windowStart) || now.isAfter(windowEnd)) {
          setState(() {
            _statusBanner = isGu
                ? 'આ QR કોડ ફક્ત કાર્યક્રમના સમયે (${matchedEvent.time}) જ માન્ય છે.'
                : 'This QR code is only valid around the event time (${matchedEvent.time}).';
            _statusIsError = true;
          });
          return;
        }
      }
    }

    setState(() {
      _processing = true;
      _statusBanner = null;
      _statusIsError = false;
    });
    HapticFeedback.mediumImpact();

    try {
      final result = await ref
          .read(attendanceRepositoryProvider)
          .scanEventQrAttendance(eventId);
      ref.invalidate(scopedAttendanceProvider);
      if (!mounted) return;
      final already = result['status'] == 'already_present';
      final evName = result['event_name']?.toString() ?? '';
      final evDate = result['event_date']?.toString() ?? '';
      final memName = result['member_name']?.toString() ?? '';
      final memNum = result['member_number']?.toString() ?? '';

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: AppColors.goldBright, width: 1.5),
          ),
          title: Row(
            children: [
              Icon(
                already ? Icons.verified_outlined : Icons.check_circle_rounded,
                color: AppColors.successGreen,
                size: 30,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  already
                      ? (isGu ? 'હાજરી પહેલેથી નોંધાયેલ છે' : 'Already Checked In')
                      : (isGu ? 'હાજરી પુરાઈ ગઈ! ✓' : 'Attendance Marked! ✓'),
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppColors.successGreen,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isGu ? 'જય સ્વામિનારાયણ 🙏' : 'Jay Swaminarayan 🙏',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryMaroon,
                ),
              ),
              const SizedBox(height: 10),
              if (evName.isNotEmpty) ...[
                TranslatedText(
                  evName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                if (evDate.isNotEmpty)
                  Text(
                    evDate,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                const SizedBox(height: 8),
              ],
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceCream,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.goldBorder),
                ),
                child: Text(
                  '#$memNum • $memName\n${isGu ? 'સ્થિતિ: હાજર (Present)' : 'Status: Present'}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).pop(true);
              },
              child: Text(isGu ? 'બરાબર (Done)' : 'Done'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusBanner = _readableError(e, isGu);
        _statusIsError = true;
      });
    } finally {
      if (mounted) {
        setState(() => _processing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final isAdminMode = widget.mode == QrScannerMode.adminScanMemberIds;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Column(
        children: [
          CurvedMaroonHeader(
            title: isAdminMode
                ? (isGu ? 'સભ્ય QR સ્કેનર' : 'Member QR Scanner')
                : (isGu ? 'QR સ્કેન હાજરી' : 'Scan QR Attendance'),
            subtitle: isAdminMode
                ? widget.eventName
                : (isGu
                    ? 'એડમિન સ્ક્રીન પરનો ઇવેન્ટ QR સ્કેન કરો'
                    : 'Point camera at Event QR code'),
            actions: [
              IconButton(
                icon: Icon(
                  _torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                  color: Colors.white,
                ),
                onPressed: () async {
                  await _scannerCtrl.toggleTorch();
                  if (mounted) setState(() => _torchOn = !_torchOn);
                },
              ),
              IconButton(
                icon: const Icon(
                  Icons.cameraswitch_rounded,
                  color: Colors.white,
                ),
                onPressed: () => _scannerCtrl.switchCamera(),
              ),
            ],
          ),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  key: ValueKey('qr_scanner_$_scannerRebuildKey'),
                  controller: _scannerCtrl,
                  onDetect: (cap) => _onDetect(cap, isGu),
                  errorBuilder: (context, error, child) {
                    final isPermDenied =
                        error.errorCode == MobileScannerErrorCode.permissionDenied;
                    final msg = isPermDenied
                        ? (isGu
                            ? 'QR સ્કેન કરવા માટે કેમેરાની પરવાનગી આપો.'
                            : 'Camera permission is required to scan QR codes.')
                        : (error.errorDetails?.message?.isNotEmpty == true
                            ? error.errorDetails!.message!
                            : (isGu
                                ? 'કેમેરા શરૂ કરવામાં સમસ્યા આવી.'
                                : 'Unable to start camera.'));
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.videocam_off_rounded,
                              color: AppColors.goldLight,
                              size: 48,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              msg,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 14),
                            ElevatedButton.icon(
                              onPressed: _retryScanner,
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: Text(
                                isGu ? 'ફરી પ્રયાસ કરો' : 'Retry Camera',
                              ),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: () => _scanFromGallery(isGu),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.goldLight,
                                side: const BorderSide(
                                  color: AppColors.goldLight,
                                ),
                              ),
                              icon: const Icon(Icons.photo_library_outlined,
                                  size: 18),
                              label: Text(
                                isGu
                                    ? 'ગેલેરીમાંથી QR સ્કેન કરો'
                                    : 'Scan QR from Gallery',
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                Center(
                  child: Container(
                    width: 260,
                    height: 260,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: AppColors.goldBright,
                        width: 3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.goldBright.withValues(alpha: 0.25),
                          blurRadius: 18,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_processing)
                  Container(
                    color: Colors.black.withValues(alpha: 0.55),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(
                            color: AppColors.goldLight,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            isGu
                                ? 'હાજરી નોંધાઈ રહી છે...'
                                : 'Marking attendance...',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 24,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_statusBanner != null)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: _statusIsError
                                ? AppColors.errorRed
                                : AppColors.successGreen,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            _statusBanner!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.goldBright.withValues(alpha: 0.7),
                          ),
                        ),
                        child: Text(
                          isAdminMode
                              ? (isGu
                                  ? 'સભ્યનું ડિજિટલ ID QR સ્કેન કરો (${_scannedInSession.length} સ્કેન થયા)'
                                  : 'Scan Member Digital ID QR (${_scannedInSession.length} scanned)')
                              : (isGu
                                  ? 'સભા / કાર્યક્રમનો મોટો QR કોડ ચોરસ ફ્રેમમાં રાખો — તમારી હાજરી તરત પુરાઈ જશે.'
                                  : 'Align the Event QR code inside the golden frame to check in automatically.'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
