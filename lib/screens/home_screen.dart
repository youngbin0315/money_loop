import '../models/expense.dart';

import 'dashboard.dart';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

int countTransactions(List<int> bytes) {
  return parseExpenses(bytes).length;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? result;
  Future<void> pick() async {
    String message;
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );
      if (files.isEmpty) return;
      final items = parseExpenses(await files.first.readAsBytes());
      if (!mounted) return;
      setState(() => result = null);
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => Dashboard(items)));
      return;
    } catch (_) {
      message =
          'UTF-8 CSV의 날짜(YYYY-MM-DD), 가맹점, 금액(양수) 열을 확인하세요. 최대 5,000건입니다.';
    }
    if (mounted) setState(() => result = message);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.all_inclusive_rounded,
                          color: blue,
                          size: 36,
                        ),
                        SizedBox(width: 8),
                        Text(
                          '머니루프',
                          style: TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: ink,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 40),
                    const Text(
                      '내 소비 흐름을\n한눈에 살펴보세요',
                      style: TextStyle(
                        fontSize: 30,
                        height: 1.32,
                        fontWeight: FontWeight.w800,
                        color: ink,
                        letterSpacing: -1,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '은행이나 카드 앱에서 내려받은 거래 내역을\nCSV 파일로 불러오세요.',
                      style: body,
                    ),
                    const SizedBox(height: 28),
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: const Color(0xfff1f6ff),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Column(
                        children: [
                          _Feature(
                            Icons.pie_chart_rounded,
                            '월별 소비 분석',
                            '가장 많이 쓴 곳과 남은 금액을 확인해요.',
                          ),
                          SizedBox(height: 22),
                          _Feature(
                            Icons.manage_search_rounded,
                            '거래 내역 검색',
                            '가맹점과 카테고리로 지출을 찾아요.',
                          ),
                          SizedBox(height: 22),
                          _Feature(
                            Icons.autorenew_rounded,
                            '정기 구독 확인',
                            '계속 결제되는 서비스를 살펴봐요.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text('CSV 파일 형식 안내', style: body),
                      children: [
                        Padding(
                          padding: EdgeInsets.only(bottom: 16),
                          child: Text(
                            '첫 줄에 날짜, 가맹점, 금액 열이 필요해요. 날짜는 YYYY-MM-DD, 지출은 양의 정수로 입력하세요. UTF-8 파일로 최대 5,000건까지 읽을 수 있어요.',
                            style: hint,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 10, 24, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (result != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          result!,
                          style: const TextStyle(color: Colors.red),
                        ),
                      ),
                    const Text(
                      '서버 분석을 선택하기 전까지 기기에서만 처리해요.',
                      textAlign: TextAlign.center,
                      style: hint,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      style: primary,
                      onPressed: pick,
                      icon: const Icon(Icons.upload_file_rounded),
                      label: const Text('CSV 불러오기'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Feature extends StatelessWidget {
  final IconData icon;
  final String label, description;
  const _Feature(this.icon, this.label, this.description);
  @override
  Widget build(BuildContext context) => Row(
    children: [
      CircleAvatar(
        backgroundColor: Colors.white,
        child: Icon(icon, color: blue),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 17,
                color: ink,
              ),
            ),
            Text(description, style: hint),
          ],
        ),
      ),
    ],
  );
}
