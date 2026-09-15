import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Kategori yang sedang difilter di Dashboard.
/// `null` = tampilkan semua transaksi.
final selectedCategoryFilterProvider = StateProvider<String?>((ref) => null);
