import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:money_loop/models/expense.dart';
import 'package:money_loop/screens/dashboard.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  List<Expense> read(String s) => parseExpenses(utf8.encode('날짜,가맹점,금액\n$s'));
  test('존재하지 않는 날짜와 음수 거부', () {
    expect(() => read('2026-02-30,카페,1'), throwsFormatException);
    expect(() => read('2026-01-30,카페,-1'), throwsFormatException);
  });
  testWidgets('천 단위 금액과 월 선택', (tester) async {
    final items = read('2026-01-01,예시서점,"12,000"\n2026-02-01,예시카페,4000');
    await tester.pumpWidget(MaterialApp(home: Dashboard(items)));
    await tester.pumpAndSettle();
    expect(find.text('16,000원'), findsOneWidget);
    expect(find.textContaining('문화'), findsOneWidget);
    await tester.tap(find.text('전체'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2026-02').last);
    await tester.pumpAndSettle();
    expect(find.text('4,000원'), findsWidgets);
    expect(find.textContaining('문화'), findsNothing);
  });

  testWidgets('가맹점 검색과 카테고리 필터를 함께 적용하고 해제한다', (tester) async {
    final items = read(
      '2026-01-01,ABC서점,12000\n2026-02-01,ABC카페,4000\n2026-02-02,달카페,2000',
    );
    await tester.pumpWidget(MaterialApp(home: Dashboard(items)));
    await tester.tap(find.text('내역'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'abc');
    await tester.pumpAndSettle();
    expect(find.text('16,000원'), findsOneWidget);
    await tester.tap(find.text('전체 카테고리'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('카페').last);
    await tester.pumpAndSettle();
    expect(find.text('1건'), findsOneWidget);
    expect(find.text('ABC카페'), findsOneWidget);
    expect(find.text('ABC서점'), findsNothing);
    await tester.tap(find.byTooltip('검색어 지우기'));
    await tester.pumpAndSettle();
    expect(find.text('6,000원'), findsOneWidget);
    expect(find.text('2건'), findsOneWidget);
  });
}
