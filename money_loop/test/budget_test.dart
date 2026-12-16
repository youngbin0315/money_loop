import 'package:flutter_test/flutter_test.dart';
import 'package:money_loop/widgets/monthly_budget.dart';
import 'package:money_loop/models/expense.dart';

void main() {
  test('월 잔액에서 지출과 예비비 차감', () {
    expect(monthlyBalance(1500000, 900000, 200000), 400000);
    expect(monthlyBalance(500000, 600000, 100000), -200000);
  });
  test('구독 서비스와 일반 매장 구분', () {
    String category(String name) => Expense('2026-11-01', name, 10000).category;
    expect(category('OPENAI *CHATGPT SUBSCR'), '구독');
    expect(category('쿠팡플레이'), '구독');
    expect(category('멜론카페'), '카페');
    expect(category('OPENAI API'), isNot('구독'));
  });
}
