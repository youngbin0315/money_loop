import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

int monthlyBalance(int income, int spending, int reserve) =>
    income - spending - reserve;

class MonthlyBudget extends StatefulWidget {
  final String month;
  final int spending;

  final String Function(int) format;
  const MonthlyBudget({
    super.key,
    required this.month,
    required this.spending,

    required this.format,
  });
  @override
  State<MonthlyBudget> createState() => _MonthlyBudgetState();
}

class _MonthlyBudgetState extends State<MonthlyBudget> {
  static const storage = FlutterSecureStorage();
  String get keyName => 'budget_v1';
  int? income;
  int reserve = 0;
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final value = await storage.read(key: keyName);
      if (value != null) {
        final saved = jsonDecode(value) as List;
        income = saved[0] as int;
        amount.text = income.toString();
        reserve = saved[1] as int;
      }
    } catch (_) {
      error = '저장된 설정을 읽지 못했어요.';
    }
    if (mounted) {
      setState(() => loading = false);
    }
  }

  final amount = TextEditingController();
  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> saveIncome() async {
    if (loading) return;
    final raw = amount.text.trim();
    final digits = raw.replaceAll(',', '');
    if (!RegExp(r'^(\d+|\d{1,3}(,\d{3})+)$').hasMatch(raw) ||
        digits.length > 12) {
      setState(() => error = '12자리 이내의 원 단위로 입력해 주세요.');
      return;
    }
    final value = int.parse(digits);
    FocusScope.of(context).unfocus();
    setState(() => loading = true);
    try {
      await storage.write(key: keyName, value: jsonEncode([value, reserve]));
      income = value;
      error = null;
    } catch (_) {
      error = '기기에 저장하지 못했어요.';
    }
    if (mounted) {
      setState(() => loading = false);
    }
  }

  Future<void> edit() async {
    final form = GlobalKey<FormState>();
    var salary = income ?? 0;
    var hold = reserve;
    Widget field(String label, int value, void Function(int) save) =>
        TextFormField(
          initialValue: value == 0 ? '' : value.toString(),
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: label, suffixText: '원'),
          validator: (v) {
            final raw = (v ?? '').trim();
            if (raw.isEmpty && label == '남겨둘 금액') {
              return null;
            }
            if (!RegExp(r'^(\d+|\d{1,3}(,\d{3})+)$').hasMatch(raw) ||
                raw.replaceAll(',', '').length > 12) {
              return '12자리 이내의 원 단위로 입력하세요.';
            }
            return null;
          },
          onSaved: (v) =>
              save(int.tryParse((v ?? '').trim().replaceAll(',', '')) ?? 0),
        );
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('월 소득 설정'),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('모든 달에 같은 금액을 적용해요. CSV에 이미 포함된 비용은 다시 빼지 마세요.'),
                field('월 실수령액', salary, (n) => salary = n),
                field('남겨둘 금액', hold, (n) => hold = n),
                const SizedBox(height: 12),
                const Text('예비비와 CSV에 없는 예정 지출을 합쳐 입력해요. 기기에만 암호화해 저장해요.'),
              ],
            ),
          ),
        ),
        actions: [
          if (income != null)
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('설정 삭제'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                form.currentState!.save();
                Navigator.pop(context, true);
              }
            },
            child: const Text('저장'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) {
      return;
    }
    setState(() => loading = true);
    try {
      if (result) {
        await storage.write(key: keyName, value: jsonEncode([salary, hold]));
      } else {
        await storage.delete(key: keyName);
      }
      income = result ? salary : null;
      if (mounted) {
        amount.text = income?.toString() ?? '';
      }
      reserve = result ? hold : 0;
      error = null;
    } catch (_) {
      error = '설정을 변경하지 못했어요. 기기 잠금 상태를 확인해 주세요.';
    }
    if (mounted) {
      setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final balance = monthlyBalance(income ?? 0, widget.spending, reserve);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                '월 여유자금',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
            ),
            TextButton(
              onPressed: loading ? null : edit,
              child: const Text('예비비·삭제'),
            ),
          ],
        ),
        TextField(
          controller: amount,
          enabled: !loading,
          keyboardType: TextInputType.number,
          onSubmitted: (_) => saveIncome(),
          decoration: InputDecoration(
            labelText: '월 실수령액',
            hintText: '예: 1,500,000',
            suffixText: '원',
            suffixIcon: TextButton(
              onPressed: loading ? null : saveIncome,
              child: const Text('저장'),
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (error != null) Text(error!),
        if (income == null)
          const Text('월 실수령액에서 지출과 남겨둘 금액을 빼고 얼마나 남는지 확인해요.')
        else ...[
          Text('${widget.month} 기준'),
          Text(
            '${widget.format(balance.abs())} ${balance < 0 ? "부족" : "남음"}',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: balance < 0 ? Colors.red : const Color(0xff2166ed),
            ),
          ),
          Text(
            '월 실수령액  ${widget.format(income!)}\n기록된 지출  −${widget.format(widget.spending)}\n남겨둘 금액  −${widget.format(reserve)}',
            style: const TextStyle(height: 1.7),
          ),
          const SizedBox(height: 8),
          const Text('일부 거래만 불러오면 잔액이 실제보다 크게 보여요. 투자 가능 금액을 보장하지 않아요.'),
        ],
      ],
    );
  }
}
