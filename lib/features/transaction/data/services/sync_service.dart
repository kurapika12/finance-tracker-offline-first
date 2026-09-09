import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/transaction_model.dart';
import 'package:flutter/foundation.dart';

class SyncService {
  final String webAppUrl;

  SyncService(this.webAppUrl);

  Future<bool> syncTransaction(TransactionModel transaction) async {
    try {
      final response = await http.post(
        Uri.parse(webAppUrl),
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
      );

      debugPrint('Sync statusCode: ${response.statusCode}');
      return response.statusCode == 200 || response.statusCode == 302;
    } catch (e) {
      debugPrint('Sync error: $e');
      return false;
    }
  }
}
