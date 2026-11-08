import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';
import '../models/transaction_model.dart';
import 'package:flutter/foundation.dart';

class SyncService {
  final String webAppUrl;
  final Duration timeout;

  SyncService(this.webAppUrl, {this.timeout = const Duration(seconds: 15)});

  bool get isConfigured {
    final url = webAppUrl.trim();
    return url.startsWith('http') && url.contains('/exec');
  }

  Future<bool> syncTransaction(TransactionModel transaction) async {
    if (!isConfigured) {
      debugPrint('Sync skipped: webAppUrl belum dikonfigurasi');
      return false;
    }
    try {
      final response = await http
          .post(
            Uri.parse(webAppUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'uuid': transaction.uuid,
              'type': transaction.type.name,
              'amount': transaction.amount,
              'category': transaction.category,
              'note': transaction.note ?? '',
              'date': transaction.date.toIso8601String(),
              'createdAt': transaction.createdAt.toIso8601String(),
              'updatedAt': transaction.updatedAt.toIso8601String(),
            }),
          )
          .timeout(timeout);

      debugPrint('Sync statusCode: ${response.statusCode}');
      return response.statusCode == 200 || response.statusCode == 302;
    } catch (e) {
      debugPrint('Sync error: $e');
      return false;
    }
  }

  Future<bool> syncDelete(String uuid) async {
    if (!isConfigured) {
      debugPrint('Sync delete skipped: webAppUrl belum dikonfigurasi');
      return false;
    }
    try {
      final response = await http
          .post(
            Uri.parse(webAppUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'action': 'delete', 'uuid': uuid}),
          )
          .timeout(timeout);

      debugPrint('Sync delete statusCode: ${response.statusCode}');
      return response.statusCode == 200 || response.statusCode == 302;
    } catch (e) {
      debugPrint('Sync delete error: $e');
      return false;
    }
  }

  /// Tarik semua transaksi dari Google Sheets (dua arah).
  /// Memakai GET agar redirect Apps Script tidak menghilangkan body.
  /// `null` berarti pull gagal (offline/server error), `[]` berarti sukses
  /// tetapi belum ada data.
  Future<List<TransactionModel>?> fetchTransactions() async {
    if (!isConfigured) {
      debugPrint('Pull skipped: webAppUrl belum dikonfigurasi');
      return null;
    }
    try {
      final base = Uri.parse(webAppUrl);
      final uri = base.replace(
        queryParameters: {...base.queryParameters, 'action': 'pull'},
      );
      final response = await http.get(uri).timeout(timeout);
      debugPrint('Pull statusCode: ${response.statusCode}');
      if (response.statusCode != 200) return null;

      final decoded = jsonDecode(response.body);
      final raw = _extractList(decoded);
      final result = <TransactionModel>[];
      for (final item in raw) {
        if (item is! Map) continue;
        final map = item.map((key, value) => MapEntry('$key', value));
        final uuid = '${map['uuid'] ?? ''}'.trim();
        final amount = _parseAmount(map['amount']);
        if (amount <= 0) continue;

        final date = _parseDate(map['date']) ?? DateTime.now();
        final createdAt = _parseDate(map['createdAt']) ?? date;
        final updatedAt = _parseDate(map['updatedAt']) ?? date;
        final note = '${map['note'] ?? ''}'.trim();

        result.add(
          TransactionModel()
            ..uuid = uuid.isEmpty ? const Uuid().v4() : uuid
            ..type = _parseType(map['type'])
            ..amount = amount
            ..category = '${map['category'] ?? ''}'.trim()
            ..note = note.isEmpty ? null : note
            ..date = date
            ..createdAt = createdAt
            ..updatedAt = updatedAt
            ..syncStatus = SyncStatus.synced,
        );
      }
      return result;
    } catch (e) {
      debugPrint('Pull error: $e');
      return null;
    }
  }

  List<dynamic> _extractList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map) {
      final map = decoded.map((key, value) => MapEntry('$key', value));
      for (final key in ['data', 'transactions', 'rows', 'items']) {
        final value = map[key];
        if (value is List) return value;
      }
      final ok = map['ok'];
      if (ok == false) {
        debugPrint('Pull ditolak server: ${map['error'] ?? '-'}');
      }
    }
    return const [];
  }

  TransactionType _parseType(dynamic value) {
    final text = '${value ?? ''}'.toLowerCase();
    if (text.contains('income') ||
        text.contains('masuk') ||
        text.contains('pemasukan') ||
        text.contains('kredit')) {
      return TransactionType.income;
    }
    return TransactionType.expense;
  }

  double _parseAmount(dynamic value) {
    if (value is num) return value.abs().toDouble();
    var text = '${value ?? ''}'.replaceAll(RegExp(r'[^0-9,.\-]'), '').trim();
    if (text.isEmpty) return 0;
    if (text.contains(',') && text.contains('.')) {
      text = text.replaceAll('.', '').replaceAll(',', '.');
    } else if (text.contains(',')) {
      final parts = text.split(',');
      if (parts.length == 2 && parts[1].length <= 2) {
        text = '${parts[0]}.${parts[1]}';
      } else {
        text = text.replaceAll(',', '');
      }
    } else if (text.contains('.')) {
      final parts = text.split('.');
      if (parts.length > 2 || (parts.length == 2 && parts[1].length == 3)) {
        text = text.replaceAll('.', '');
      }
    }
    return double.tryParse(text)?.abs() ?? 0;
  }

  DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    if (value is num) {
      return DateTime.fromMillisecondsSinceEpoch(value.toInt());
    }
    final text = '$value'.trim();
    if (text.isEmpty) return null;

    final iso = DateTime.tryParse(text);
    if (iso != null) {
      return iso.isUtc ? iso.toLocal() : iso;
    }

    final match = RegExp(
      r'^(\d{1,2})[/-](\d{1,2})[/-](\d{2,4})$',
    ).firstMatch(text);
    if (match != null) {
      final day = int.tryParse(match.group(1)!);
      final month = int.tryParse(match.group(2)!);
      var year = int.tryParse(match.group(3)!);
      if (day != null && month != null && year != null) {
        if (year < 100) year += 2000;
        return DateTime(year, month, day);
      }
    }
    return null;
  }
}
