import '../services/report_cache.dart';

import 'package:material_ui/material_ui.dart';
import 'package:fl_chart/fl_chart.dart';

import '../models/expense.dart';
import '../widgets/monthly_budget.dart';
import '../services/agent.dart';

String won(int amount) =>
    '${amount.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},')}원';

class Dashboard extends StatefulWidget {
  final List<Expense> items;
  const Dashboard(this.items, {super.key});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  Map<String, dynamic>? result;
  bool busy = false, gemini = false, push = false;
  int page = 0;
  String query = '';
  String selectedCategory = '';
  String order = '최신순';
  bool confirming = false;

  Future<void> back() async {
    if (confirming) return;
    if (page != 0) {
      setState(() => page = 0);
      return;
    }
    confirming = true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('분석을 종료할까요?'),
        content: const Text(
          '검색 조건은 초기화돼요. 최근 저장한 리포트는 같은 거래 파일을 열면 다시 볼 수 있어요.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('계속 보기'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('분석 종료'),
          ),
        ],
      ),
    );
    confirming = false;
    if (mounted && leave == true) {
      Navigator.of(context).pop();
    }
  }

  String month = '전체';
  static const peers = {
    '대학(원)생·휴학생': (681000, '대학내일20대연구소 · 2025년 조사 103명'),
    '29세 이하 1인 가구': (1495000, '통계청 가계동향조사 · 2017년'),
    '30대 1인 가구': (1768000, '통계청 가계동향조사 · 2017년'),
    '전체 1인 가구': (1689000, '국가데이터처 · 2024년 지출'),
  };
  String peer = peers.keys.first;
  String? error;
  bool restored = false, loadingCache = true;
  late final String fileId = fingerprint(widget.items);
  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    try {
      final saved = await ReportCache.read(fileId, widget.items.length);
      if (mounted && saved != null) {
        result = saved;
        restored = true;
      }
    } catch (_) {
      error = '저장된 리포트를 읽지 못했어요. 기기 분석은 계속 사용할 수 있어요.';
    } finally {
      if (mounted) {
        setState(() => loadingCache = false);
      }
    }
  }

  Future<void> clearReport() async {
    try {
      await ReportCache.clear();
      if (mounted) {
        setState(() {
          result = null;
          restored = false;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('저장된 리포트를 삭제하지 못했어요.')));
      }
    }
  }

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final data = await analyze(widget.items, '', gemini, push);
      final previous = result;
      if (gemini && data['response_model'] == null) {
        error = data['report'] ?? '추가 분석이 지연되고 있어요.';
        if (previous?['response_model'] != null) {
          return;
        }
        data.remove('report');
      }
      if (!gemini && previous?['response_model'] != null) {
        data['report'] = previous!['report'];
        data['response_model'] = previous['response_model'];
      }
      if (!mounted) return;
      setState(() {
        result = data;
        restored = !gemini && data['response_model'] != null;
      });
      try {
        await ReportCache.save(fileId, data);
      } catch (_) {
        error = '기기에 결과를 저장하지 못했어요.';
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = push
              ? '서버와 알림 설정, 알림 권한을 확인하세요.'
              : '서버 연결을 확인하세요. 잠시 후 다시 시도해 주세요.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final months = items.map((e) => e.date.substring(0, 7)).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    final indices = List.generate(
      items.length,
      (i) => i,
    ).where((i) => month == '전체' || items[i].date.startsWith(month)).toList();
    String category(int i) => result?['labels'][i] ?? items[i].category;
    final sums = <String, int>{};
    var total = 0;
    for (final i in indices) {
      total += items[i].amount;
      sums[category(i)] = (sums[category(i)] ?? 0) + items[i].amount;
    }
    final entries = sums.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    const colors = [
      blue,
      Color(0xff32b6a0),
      Color(0xff8568ee),
      Color(0xffffb443),
      Color(0xffed7380),
      Color(0xff53bbee),
      Color(0xff99a4b6),
    ];
    final categories = List.generate(items.length, category).toSet().toList()
      ..sort();
    final filter = categories.contains(selectedCategory)
        ? selectedCategory
        : '';
    final keyword = query.toLowerCase();
    final visible =
        indices
            .where(
              (i) =>
                  (filter.isEmpty || category(i) == filter) &&
                  items[i].name.toLowerCase().contains(keyword),
            )
            .toList()
          ..sort((a, b) {
            final x = items[a], y = items[b];
            final comparison = switch (order) {
              '과거순' => x.date.compareTo(y.date),
              '높은 금액순' => y.amount.compareTo(x.amount),
              '낮은 금액순' => x.amount.compareTo(y.amount),
              _ => y.date.compareTo(x.date),
            };
            return comparison != 0 ? comparison : a.compareTo(b);
          });
    final shownTotal = page == 1
        ? visible.fold<int>(0, (sum, i) => sum + items[i].amount)
        : total;
    final budgetMonth = month == '전체' ? months.first : month;
    final spending = items
        .where((e) => e.date.startsWith(budgetMonth))
        .fold<int>(0, (sum, e) => sum + e.amount);
    final data = result;
    final reference = peers[peer]!;
    final delta = spending - reference.$1;
    final alerts = (data?['alerts'] as List? ?? [])
        .whereType<String>()
        .where((s) => s.startsWith('정기 구독 후보 · '))
        .toList();
    final comment = (data?['report'] as String? ?? '').split('\n\n응답 모델').first;
    final failed =
        data?['response_model'] == null &&
        (comment.startsWith('Gemini 오류') ||
            comment.startsWith('분석 오류') ||
            comment.contains('서버 API 키') ||
            comment.startsWith('분석 응답') ||
            comment.contains('연결하지 못했어요'));
    final peerPanel = panel([
      const Text('또래와 비교하기', style: title),
      DropdownButton<String>(
        isExpanded: true,
        value: peer,
        items: [
          for (final p in peers.keys)
            DropdownMenuItem(value: p, child: Text(p)),
        ],
        onChanged: (v) => setState(() => peer = v!),
      ),
      Text(
        '$budgetMonth · 평균 대비 ${delta > 0
            ? '+'
            : delta < 0
            ? '−'
            : ''}${won(delta.abs())}',
        style: body,
      ),
      const SizedBox(height: 10),
      for (final pair in [('내 지출', spending), ('월평균', reference.$1)]) ...[
        Row(
          children: [
            Expanded(child: Text(pair.$1)),
            Text(won(pair.$2)),
          ],
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: pair.$2 / (spending > reference.$1 ? spending : reference.$1),
          color: pair.$1 == '내 지출' ? blue : muted,
          minHeight: 8,
        ),
        const SizedBox(height: 12),
      ],
      Text(
        '${reference.$2}\n월 전체 내역인지 확인해 주세요. 조사 시점과 지출 범위가 다를 수 있어요.',
        style: hint,
      ),
    ]);
    final content = <Widget>[
      if (page < 2)
        panel([
          Row(
            children: [
              DropdownButton<String>(
                value: month,
                underline: const SizedBox(),
                items: [
                  for (final m in ['전체', ...months])
                    DropdownMenuItem(value: m, child: Text(m)),
                ],
                onChanged: (v) => setState(() => month = v!),
              ),
              const Spacer(),
              Text(
                '${page == 1 ? visible.length : indices.length}건',
                style: hint,
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              won(shownTotal),
              style: const TextStyle(
                color: ink,
                fontSize: 34,
                fontWeight: FontWeight.w800,
                letterSpacing: -1,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            page == 1
                ? '검색 결과 합계'
                : month == '전체'
                ? '전체 기간 지출'
                : '선택한 달의 지출',
            style: hint,
          ),
        ]),
      if (page == 0) ...[
        panel([
          const Text('카테고리별 지출', style: title),
          const SizedBox(height: 18),
          SizedBox(
            height: 136,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(
                  PieChartData(
                    centerSpaceRadius: 48,
                    sectionsSpace: 2,
                    sections: [
                      for (final (i, e) in entries.indexed)
                        PieChartSectionData(
                          value: e.value.toDouble(),
                          radius: 19,
                          color: colors[i],
                          showTitle: false,
                        ),
                    ],
                  ),
                ),
                Text(
                  '${(entries.first.value * 100 / total).round()}%',
                  style: title,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          for (final (i, e) in entries.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.circle, size: 11, color: colors[i]),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      '${e.key}  ${(100 * e.value / total).toStringAsFixed(1)}%',
                      style: hint,
                    ),
                  ),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        won(e.value),
                        style: const TextStyle(
                          color: ink,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ]),
        panel([
          MonthlyBudget(month: budgetMonth, spending: spending, format: won),
        ]),
        peerPanel,
        panel([
          const Text('가장 큰 지출', style: title),
          const SizedBox(height: 10),
          transaction(
            indices.reduce(
              (a, b) => items[a].amount >= items[b].amount ? a : b,
            ),
            category,
          ),
        ]),
        FilledButton(
          style: primary,
          onPressed: () => setState(() => page = 2),
          child: const Text('구독과 소비 리포트 확인하기'),
        ),
      ],
      if (page == 1)
        TextField(
          onChanged: (v) => setState(() => query = v.trim()),
          controller: search,
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            prefixIcon: const Icon(Icons.search),
            hintText: '가맹점명으로 거래 검색',
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: '검색어 지우기',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      search.clear();
                      setState(() => query = '');
                    },
                  ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      if (page == 1)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: DropdownButton<String>(
                  value: filter,
                  isExpanded: true,
                  icon: const Icon(Icons.keyboard_arrow_down),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('전체 카테고리')),
                    for (final name in categories)
                      DropdownMenuItem(value: name, child: Text(name)),
                  ],
                  onChanged: (value) =>
                      setState(() => selectedCategory = value ?? ''),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: order,
                  items: [
                    for (final label in ['최신순', '과거순', '높은 금액순', '낮은 금액순'])
                      DropdownMenuItem(value: label, child: Text(label)),
                  ],
                  onChanged: (value) => setState(() => order = value!),
                ),
              ),
            ],
          ),
        ),
      if (page == 1 && visible.isEmpty)
        const Padding(padding: EdgeInsets.all(28), child: Text('검색 결과가 없어요.')),
      if (page == 3) ...[
        panel([
          const Text('최근 리포트', style: title),
          const Text(
            '마지막 서버 분석 1건을 기기에 암호화해 보관해요. 다른 파일을 분석하면 교체돼요.',
            style: hint,
          ),
          TextButton(
            onPressed: busy || loadingCache ? null : clearReport,
            child: const Text('저장한 리포트 삭제'),
          ),
        ]),
        panel([
          const Text('분석 서비스', style: title),
          const SizedBox(height: 12),
          Text(
            '거래 분류 · ${data?["model"] ?? "기기 내 규칙"}\n이상 지출 탐지 · Isolation Forest\n구독 판정 · 결제 주기와 금액 규칙\n소비 코멘트 · Google Gemini API\n모델 · ${data?["response_model"] ?? data?["requested_model"] ?? "gemini-3.5-flash-lite"}\n서버 · FastAPI\n$endpoint\n알림 · Firebase Cloud Messaging',
            style: body,
          ),
          if (failed) Text(comment, style: hint),
        ]),
        panel([
          const Text('데이터 사용', style: title),
          const Text(
            '소득과 예비비는 기기에만 저장해요. 서버 분석을 누를 때만 거래 날짜·가맹점·금액을 전송해요.',
            style: body,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: gemini,
            onChanged: busy ? null : (v) => setState(() => gemini = v),
            title: const Text('AI 추가 코멘트'),
            subtitle: const Text('분류별 합계만 Google에 전송해요.'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: push,
            onChanged: busy ? null : (v) => setState(() => push = v),
            title: const Text('구독 확인 알림'),
            subtitle: const Text('기기 토큰은 서버에서 약 24시간 보관해요.'),
          ),
        ]),
      ],
      if (page == 2) ...[
        panel([
          const Text('머니루프 코멘트', style: title),
          const SizedBox(height: 12),
          if (restored) const Text('저장된 리포트를 불러왔어요.', style: hint),
          Text(spendingStory(items, category, won), style: body),
          if (comment.isNotEmpty && !failed) ...[
            const SizedBox(height: 16),
            Text(comment, style: body),
          ],
          if (failed)
            const Text('추가 코멘트를 받지 못했어요. 설정에서 연결 상태를 확인하세요.', style: hint),
        ]),
        if (data != null) ...[
          panel([
            Text('구독 확인 · ${alerts.length}건', style: title),
            Text('가맹점과 결제 주기로 찾은 구독 후보예요.', style: hint),
            if (alerts.isEmpty) const Text('확인할 구독이 없어요.', style: body),
            for (final item in alerts.take(3))
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(item.replaceFirst('정기 구독 후보 · ', ''), style: body),
              ),
            if (alerts.length > 3)
              ExpansionTile(
                title: Text('나머지 ${alerts.length - 3}건 보기'),
                children: [
                  for (final item in alerts.skip(3)) Text(item, style: body),
                ],
              ),
            if (data['push'] != null) Text(data['push'], style: hint),
          ]),
          peerPanel,
          panel([
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('지출 안정성과 모의 배분'),
              children: [
                for (final line in data['notes'])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(line, style: body),
                  ),
                const Text('교육용 모의 계산이며 실제 투자 성향과 다를 수 있어요.', style: hint),
              ],
            ),
          ]),
        ],
        panel([
          const Text('전체 기간 분석 설정', style: title),
          const SizedBox(height: 10),
          const Text(
            '전체 거래의 날짜·가맹점·금액을 전송하고 최근 결과 1건을 기기에 암호화해 저장해요.',
            style: body,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: gemini,
            onChanged: busy ? null : (v) => setState(() => gemini = v),
            title: const Text('AI 추가 코멘트'),
            subtitle: const Text('분류별 합계만 Google에 전송해요.'),
          ),
          if (error != null)
            Text(error!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: primary,
              onPressed: busy || loadingCache ? null : submit,
              child: Text(
                busy
                    ? '분석 중…'
                    : data == null
                    ? '서버로 보내고 분석'
                    : '새로 분석하기',
              ),
            ),
          ),
        ]),
      ],
    ];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          back();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(onPressed: back),
          backgroundColor: const Color(0xfff3f5f8),
          title: Text(['소비 한눈에', '거래 내역', 'AI 리포트', '설정'][page], style: title),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: ListView.builder(
                key: PageStorageKey<int>(page),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(16),
                itemCount: content.length + (page == 1 ? visible.length : 0),
                itemBuilder: (_, i) => i < content.length
                    ? content[i]
                    : transaction(visible[i - content.length], category),
              ),
            ),
          ),
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: Colors.white,
          indicatorColor: const Color(0xffe3efff),
          selectedIndex: page,
          onDestinationSelected: (i) => setState(() => page = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.pie_chart_rounded),
              label: '소비',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_rounded),
              label: '내역',
            ),
            NavigationDestination(
              icon: Icon(Icons.auto_awesome_rounded),
              label: 'AI 리포트',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_rounded),
              label: '설정',
            ),
          ],
        ),
      ),
    );
  }

  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Widget transaction(int i, String Function(int) category) {
    final e = widget.items[i];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(e.name, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text('${e.date} · ${category(i)}'),
      trailing: Text(
        won(e.amount),
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
    );
  }
}

const blue = Color(0xff2166ed),
    ink = Color(0xff192538),
    muted = Color(0xff52647b);
const title = TextStyle(fontSize: 20, color: ink, fontWeight: FontWeight.w700);
const hint = TextStyle(fontSize: 14, color: muted, height: 1.5);
const body = TextStyle(fontSize: 16, color: ink, height: 1.65);
final primary = FilledButton.styleFrom(
  backgroundColor: blue,
  foregroundColor: Colors.white,
  minimumSize: const Size(0, 56),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
);
Widget panel(List<Widget> children) => Container(
  margin: const EdgeInsets.only(bottom: 14),
  padding: const EdgeInsets.all(20),
  decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(24),
  ),
  child: Material(
    color: Colors.white,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  ),
);
