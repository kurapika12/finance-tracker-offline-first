import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'sync_service.dart';

// Ganti dengan Web App URL dari Apps Script Editor (Publish > Deploy as web app).
const String kGoogleAppsScriptUrl = 'diganti_dengan_url_web_app_anda';

final syncServiceProvider = Provider<SyncService>((ref) {
  return SyncService(kGoogleAppsScriptUrl);
});
