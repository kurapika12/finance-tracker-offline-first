import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bulan yang sedang dipilih di halaman Analisa.
/// `null` = semua bulan (default).
final insightMonthFilterProvider = StateProvider<DateTime?>((ref) => null);
