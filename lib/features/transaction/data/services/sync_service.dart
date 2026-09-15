import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/transaction_model.dart';
import 'package:flutter/foundation.dart';

class SyncService {
  final String webAppUrl;
  final Duration timeout;

  SyncService(this.webAppUrl, {this.timeout = const Duration(seconds: 15)});

  bool get isConfigured => webAppUrl.trim().isNotEmpty;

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
}
