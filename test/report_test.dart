import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:money_loop/services/report_cache.dart';
import 'package:money_loop/models/expense.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final rows = [
    Expense('2026-10-01', '카페', 5000),
    Expense('2026-11-01', '마트', 15000),
  ];
  test('전월 변화와 큰 결제 제외 금액', () {
    final story = spendingStory(rows, (i) => rows[i].category, (n) => '${n}원');
    expect(story, contains('10000원 늘었어요'));
    expect(story, contains('75.0%'));
    expect(story, contains('5000원'));
  });
  test('같은 거래만 암호화 저장소에서 복원하고 삭제', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final id = fingerprint(rows);
    await ReportCache.save(id, {
      'labels': ['카페', '쇼핑'],
      'report': '지난 코멘트',
    });
    expect((await ReportCache.read(id, 2))?['report'], '지난 코멘트');
    expect(
      await ReportCache.read(fingerprint(rows.reversed.toList()), 2),
      isNull,
    );
    await ReportCache.clear();
    expect(await ReportCache.read(id, 2), isNull);
  });
}
