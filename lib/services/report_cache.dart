import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/expense.dart';

String fingerprint(List<Expense> rows) =>
    sha256.convert(utf8.encode(jsonEncode(rows))).toString();

class ReportCache {
  static const storage = FlutterSecureStorage();
  static const key = 'moneyloop.lastReport.v1';
  static Future<void> clear() => storage.delete(key: key);
  static Future<void> save(String id, Map<String, dynamic> data) async {
    final fields = {
      for (final k in [
        'labels',
        'model',
        'notes',
        'alerts',
        'summary',
        'insight',
        'requested_model',
        'response_model',
        'report',
      ])
        if (data[k] != null) k: data[k],
    };
    await storage.write(
      key: key,
      value: jsonEncode({'id': id, 'data': fields}),
    );
  }

  static Future<Map<String, dynamic>?> read(String id, int count) async {
    final raw = await storage.read(key: key);
    if (raw == null) return null;
    final obj = jsonDecode(raw);
    if (obj['id'] != id || obj['data']['labels'].length != count) return null;
    return obj['data'] as Map<String, dynamic>;
  }
}

String spendingStory(
  List<Expense> items,
  String Function(int) category,
  String Function(int) won,
) {
  final months = <String, int>{}, sums = <String, int>{};
  int total = 0, largest = 0;
  for (var i = 0; i < items.length; i++) {
    final item = items[i], m = item.date.substring(0, 7), c = category(i);
    months[m] = (months[m] ?? 0) + item.amount;
    sums[c] = (sums[c] ?? 0) + item.amount;
    total += item.amount;
    if (item.amount > items[largest].amount) {
      largest = i;
    }
  }
  final keys = months.keys.toList()..sort();
  final latest = keys.last;
  final date = DateTime.parse('$latest-01');
  final prev = DateTime(
    date.year,
    date.month - 1,
  ).toIso8601String().substring(0, 7);
  final top = sums.entries.reduce((a, b) => a.value >= b.value ? a : b);
  final peak = items[largest];
  final lines = [
    '전체 ${items.length}건에서 ${won(total)}을 썼어요. 가장 큰 항목은 ${top.key}로, ${won(top.value)}(${(top.value * 100 / total).toStringAsFixed(1)}%)예요.',
  ];
  if (months.containsKey(prev)) {
    final diff = months[latest]! - months[prev]!;
    lines.add(
      '$latest 지출은 ${won(months[latest]!)}으로, $prev 대비 ${diff == 0 ? "변동이 없어요" : won(diff.abs()) + (diff > 0 ? " 늘었어요" : " 줄었어요")}. 두 달 모두 한 달치 기록인지 확인해 보세요.',
    );
  }
  final share = peak.amount / total;
  lines.add(
    '가장 큰 결제는 ${peak.date} ${peak.name}의 ${won(peak.amount)}이에요. ' +
        (share >= 0.3
            ? '이 한 건을 제외한 지출은 ${won(total - peak.amount)}이에요. 다음 달에도 발생할 비용인지 확인해 보세요.'
            : '${top.key} 내역을 금액순으로 정렬해 자주 쓰는 곳과 큰 결제를 구분해 보세요.'),
  );
  return lines.join('\n\n');
}
