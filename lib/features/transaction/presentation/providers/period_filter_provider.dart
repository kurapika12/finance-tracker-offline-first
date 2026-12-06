import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/period_filter.dart';

/// Periode yang sedang dipilih di **Dashboard dan Analisa** (satu state
/// bersama) sehingga kedua halaman selalu menampilkan periode yang sama.
///
/// Default `allTime` mempertahankan perilaku lama (seluruh data tampil)
/// sampai pengguna memilih periode lain (lihat ADR-016).
final periodFilterProvider = StateProvider<PeriodFilter>(
  (ref) => PeriodFilter.allTime,
);
