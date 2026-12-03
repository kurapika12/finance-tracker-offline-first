import 'dart:ffi';
import 'dart:io';

import 'package:isar_community/isar.dart';

/// Inisialisasi native library Isar Core untuk test.
///
/// Prioritas: cari DLL dari paket `isar_community_flutter_libs` di pub cache
/// pengembang; bila tidak ketemu, unduh otomatis.
Future<void> initIsarForTest() async {
  if (Isar.instanceNames.isNotEmpty) return;
  final libPath = _findIsarLibrary();
  if (libPath != null) {
    await Isar.initializeIsarCore(libraries: {Abi.current(): libPath});
  } else {
    await Isar.initializeIsarCore(download: true);
  }
}

String? _findIsarLibrary() {
  if (!Platform.isWindows) return null;
  final env = Platform.environment;
  final roots = <String>[
    if (env['PUB_CACHE'] != null) env['PUB_CACHE']!,
    if (env['LOCALAPPDATA'] != null) '${env['LOCALAPPDATA']}\\Pub\\Cache',
    if (env['USERPROFILE'] != null)
      '${env['USERPROFILE']}\\AppData\\Local\\Pub\\Cache',
  ];
  for (final root in roots) {
    final hosted = Directory('$root\\hosted\\pub.dev');
    if (!hosted.existsSync()) continue;
    for (final entry in hosted.listSync()) {
      if (entry is! Directory) continue;
      if (!entry.path.contains('isar_community_flutter_libs-')) continue;
      final dll = File('${entry.path}\\windows\\libisar.dll');
      if (dll.existsSync()) return dll.path;
    }
  }
  return null;
}

int _openCount = 0;

/// Instance Isar terisolir: direktori + nama unik per pemanggilan.
class TestIsar {
  TestIsar._(this.isar, this.directory, this.name);

  final Isar isar;
  final Directory directory;
  final String name;

  /// Buka kembali file yang sama dengan skema berbeda.
  ///
  /// Dipakai untuk mensimulasikan upgrade aplikasi: database dibuat oleh versi
  /// lama, lalu dibuka oleh versi baru.
  Future<TestIsar> reopen({
    required List<CollectionSchema<dynamic>> schemas,
  }) async {
    await isar.close();
    final reopened = await Isar.open(
      schemas,
      directory: directory.path,
      name: name,
      inspector: false,
    );
    return TestIsar._(reopened, directory, name);
  }

  Future<void> close() async {
    await isar.close(deleteFromDisk: true);
    try {
      if (directory.existsSync()) {
        await directory.delete(recursive: true);
      }
    } catch (_) {
      // File mungkin sudah ikut terhapus oleh deleteFromDisk.
    }
  }
}

Future<TestIsar> openTestIsar({
  required List<CollectionSchema<dynamic>> schemas,
}) async {
  final directory = await Directory.systemTemp.createTemp('duitku_isar_');
  final name = 'test_${_openCount++}';
  final isar = await Isar.open(
    schemas,
    directory: directory.path,
    name: name,
    inspector: false,
  );
  return TestIsar._(isar, directory, name);
}
