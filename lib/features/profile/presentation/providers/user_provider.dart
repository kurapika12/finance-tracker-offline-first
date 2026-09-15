import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _userNameKey = 'duitku_user_name';

final sharedPreferencesProvider = FutureProvider<SharedPreferences>((
  ref,
) async {
  return SharedPreferences.getInstance();
});

class UserNameNotifier extends AsyncNotifier<String> {
  @override
  Future<String> build() async {
    final prefs = await ref.watch(sharedPreferencesProvider.future);
    return prefs.getString(_userNameKey) ?? '';
  }

  Future<void> setName(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('Nama tidak boleh kosong');
    final prefs = await ref.read(sharedPreferencesProvider.future);
    final ok = await prefs.setString(_userNameKey, clean);
    if (!ok) throw StateError('Gagal menyimpan nama ke perangkat');
    // Assignment ini langsung me-notify semua watcher (Dashboard dsb).
    state = AsyncData(clean);
  }
}

final userNameProvider = AsyncNotifierProvider<UserNameNotifier, String>(
  UserNameNotifier.new,
);
