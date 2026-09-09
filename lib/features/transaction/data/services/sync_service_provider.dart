import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'sync_service.dart';

// Ganti dengan Web App URL dari Apps Script Langkah 8
const String kGoogleAppsScriptUrl = 'https://script.google.com/macros/s/AKfycbx7GLA4gGWCrHvKc4i3GQwJDZlK78zQvrYB9LWsPNAF3Yp2f8Ig_OveuCNhE2ka3JEG/exec';

final syncServiceProvider = Provider<SyncService>((ref) {
  return SyncService(kGoogleAppsScriptUrl);
});
