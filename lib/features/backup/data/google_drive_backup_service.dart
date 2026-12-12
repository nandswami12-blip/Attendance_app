import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final googleDriveBackupServiceProvider =
    Provider<GoogleDriveBackupService>((ref) {
  return GoogleDriveBackupService();
});

class _GoogleAuthClient extends http.BaseClient {
  final Map<String, String> _headers;
  final http.Client _inner = http.Client();

  _GoogleAuthClient(this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _inner.send(request);
  }
}

class DriveBackupFile {
  final String id;
  final String name;
  final DateTime? createdTime;

  const DriveBackupFile({
    required this.id,
    required this.name,
    this.createdTime,
  });
}

class GoogleDriveBackupService {
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: [drive.DriveApi.driveFileScope],
  );
  SupabaseClient get _client => Supabase.instance.client;

  GoogleSignInAccount? get currentAccount => _googleSignIn.currentUser;

  Future<GoogleSignInAccount?> signInSilently() =>
      _googleSignIn.signInSilently();

  Future<GoogleSignInAccount?> signIn() => _googleSignIn.signIn();

  Future<void> signOut() => _googleSignIn.signOut();

  Future<drive.DriveApi> _getDriveApi() async {
    final account = _googleSignIn.currentUser ?? await _googleSignIn.signIn();
    if (account == null) {
      throw Exception('Google Drive sign-in cancelled.');
    }
    final headers = await account.authHeaders;
    return drive.DriveApi(_GoogleAuthClient(headers));
  }

  Future<String> createManualBackup({String prefix = 'mandal_backup'}) async {
    final driveApi = await _getDriveApi();
    final snapshot =
        await _client.rpc('export_full_backup_snapshot') as Map<String, dynamic>;

    final jsonString = jsonEncode(snapshot);
    final bytes = utf8.encode(jsonString);
    final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final fileName = '${prefix}_$timestamp.json';

    final driveFile = drive.File()
      ..name = fileName
      ..mimeType = 'application/json';

    final uploaded = await driveApi.files.create(
      driveFile,
      uploadMedia: drive.Media(Stream.value(bytes), bytes.length),
    );

    await _client.from('backup_logs').insert({
      'type': 'backup',
      'drive_file_id': uploaded.id ?? '',
      'file_name': fileName,
      'status': 'success',
      'record_counts': snapshot['recordCounts'] ?? {},
      'performed_by': _client.auth.currentUser?.id,
    });

    return uploaded.id ?? '';
  }

  Future<List<DriveBackupFile>> listBackups() async {
    final driveApi = await _getDriveApi();
    final list = await driveApi.files.list(
      q: "name contains 'mandal_backup' and mimeType='application/json' and trashed=false",
      orderBy: 'createdTime desc',
      $fields: 'files(id, name, createdTime)',
    );
    return (list.files ?? [])
        .map(
          (f) => DriveBackupFile(
            id: f.id ?? '',
            name: f.name ?? '',
            createdTime: f.createdTime,
          ),
        )
        .toList();
  }

  Future<void> restoreBackup(DriveBackupFile file) async {
    await createManualBackup(prefix: 'mandal_backup_pre_restore');

    final driveApi = await _getDriveApi();
    final media = await driveApi.files.get(
      file.id,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;

    final chunks = <int>[];
    await for (final chunk in media.stream) {
      chunks.addAll(chunk);
    }
    final payload = jsonDecode(utf8.decode(chunks)) as Map<String, dynamic>;

    await _client.rpc('restore_backup_snapshot', params: {
      'p_drive_file_id': file.id,
      'p_file_name': file.name,
      'p_snapshot': payload,
    });
  }

  /// Exports full database snapshot locally as a JSON file and opens Share sheet.
  Future<void> shareLocalJsonBackup() async {
    final snapshot =
        await _client.rpc('export_full_backup_snapshot') as Map<String, dynamic>;
    final jsonString = const JsonEncoder.withIndent('  ').convert(snapshot);
    final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    final fileName = 'mandal_backup_local_$timestamp.json';

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(utf8.encode(jsonString));

    await _client.from('backup_logs').insert({
      'type': 'backup',
      'drive_file_id': 'local_share',
      'file_name': fileName,
      'status': 'success',
      'record_counts': snapshot['recordCounts'] ?? {},
      'performed_by': _client.auth.currentUser?.id,
    });

    await Share.shareXFiles(
      [XFile(file.path)],
      text: 'NAND KISHOR MANDAL LOYADHAM Backup',
    );
  }
}
