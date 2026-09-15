import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'sync_service.dart';

// Ganti dengan Web App URL dari Apps Script Editor (Publish > Deploy as web app).
const String kGoogleAppsScriptUrl = 'isi di sini dengan URL Web App dari Apps Script Editor';

final syncServiceProvider = Provider<SyncService>((ref) {
  return SyncService(kGoogleAppsScriptUrl);
});
