import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';

/// Inisialisasi data locale `id_ID` sekali saja, berjalan lazy di background.
/// UI TIDAK menunggu provider ini — halaman tampil dulu, format tanggal
/// memakai fallback sampai locale siap.
final localeReadyProvider = FutureProvider<bool>((ref) async {
  try {
    await initializeDateFormatting('id_ID', null);
    return true;
  } catch (_) {
    return false;
  }
});

/// Format tanggal `id_ID` jika locale sudah siap, fallback pola default
/// (locale sistem) jika belum — agar tidak throw saat startup.
String formatIdDate(DateTime date, String pattern, {required bool ready}) {
  if (ready) return DateFormat(pattern, 'id_ID').format(date);
  return DateFormat(pattern).format(date);
}
