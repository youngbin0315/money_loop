import 'package:material_ui/material_ui.dart';

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:money_loop/main.dart';
import 'package:money_loop/screens/dashboard.dart';
import 'package:money_loop/models/expense.dart';
import 'package:money_loop/screens/home_screen.dart';

void main() {
  testWidgets('시작 화면', (tester) async {
    await tester.pumpWidget(const MoneyLoopApp());
    expect(find.text('CSV 불러오기'), findsOneWidget);
    expect(find.text('예시 데이터로 둘러보기'), findsNothing);
  });
  test(
    'CSV 헤더 제외',
    () => expect(
      countTransactions(File('sample_data/demo.csv').readAsBytesSync()),
      2,
    ),
  );

  testWidgets('거래 검색과 분석 설정 확인', (tester) async {
    final rows = parseExpenses(
      File('sample_data/months.csv').readAsBytesSync(),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => Dashboard(rows))),
              child: const Text('CSV 불러오기'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('CSV 불러오기'));
    await tester.pumpAndSettle();
    expect(find.text('소비 한눈에'), findsOneWidget);
    await tester.tap(find.text('내역'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('최신순'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('낮은 금액순').last);
    await tester.pumpAndSettle();
    expect(
      find.byType(ListTile).first.evaluate().single.widget,
      isA<ListTile>().having(
        (tile) => (tile.title as Text).data,
        '첫 거래',
        '예시카페',
      ),
    );
    await tester.enterText(find.byType(TextField), '넷플릭스');
    await tester.pumpAndSettle();
    expect(find.text('넷플릭스'), findsWidgets);
    await tester.tap(find.text('AI 리포트'));
    await tester.pumpAndSettle();
    expect(find.text('전체 기간 분석 설정'), findsOneWidget);
    expect(find.textContaining('Gemini'), findsNothing);
    await tester.tap(find.text('설정'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Google Gemini API'), findsOneWidget);
    await tester.tap(find.text('AI 리포트').last);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('소비 한눈에'), findsOneWidget);
    await tester.tap(find.text('내역'));
    await tester.pumpAndSettle();
    expect(find.text('넷플릭스'), findsWidgets);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('소비 한눈에'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('계속 보기'));
    await tester.pumpAndSettle();
    expect(find.text('소비 한눈에'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('분석 종료'));
    await tester.pumpAndSettle();
    expect(find.text('CSV 불러오기'), findsOneWidget);
  });
}
