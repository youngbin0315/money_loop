import 'dart:convert';

import 'package:csv/csv.dart';

class Expense {
  final String date, name;
  final int amount;
  Expense(this.date, this.name, this.amount);
  Map<String, Object> toJson() => {
    'date': date,
    'name': name,
    'amount': amount,
  };

  String get category {
    final merchant = name.toLowerCase().replaceAll(RegExp(r'[\s*._-]'), '');
    const subscriptions = [
      "넷플릭스",
      "netflix",
      "디즈니플러스",
      "디즈니+",
      "disneyplus",
      "disney+",
      "티빙",
      "tving",
      "wavve",
      "웨이브구독",
      "웨이브이용권",
      "쿠팡플레이",
      "coupangplay",
      "유튜브프리미엄",
      "youtubepremium",
      "유튜브뮤직",
      "youtubemusic",
      "왓챠",
      "watcha",
      "스포티파이",
      "spotify",
      "멜론이용권",
      "멜론정기",
      "melonmusic",
      "chatgpt",
      "챗지피티",
      "챗gpt",
      "openaisubscription",
      "openai구독",
      "claudeai",
      "claudepro",
      "claudemax",
      "클로드프로",
      "클로드구독",
      "anthropicsubscription",
      "geminiadvanced",
      "geminipro",
      "googleaipro",
      "googleaiultra",
      "제미나이구독",
      "제미나이프로",
      "perplexitypro",
      "퍼플렉시티프로",
      "copilotpro",
      "깃허브코파일럿",
      "githubcopilot",
    ];
    if (!RegExp(
          'api|credits|크레딧|식당|카페|커피|치킨|김밥|피자|분식|버거|국밥|음식점|베이커리|cafe|coffee',
        ).hasMatch(merchant) &&
        (subscriptions.any(merchant.contains) ||
            const [
              '웨이브',
              '멜론',
              'claude',
              '클로드',
              'gemini',
              '제미나이',
              'openai',
              'anthropic',
            ].contains(merchant))) {
      return '구독';
    }
    const rules = {
      '식비': '식당 김밥 치킨 버거 국밥 피자 분식',
      '카페': '카페 커피 스타벅스 이디야 투썸',
      '교통': '택시 철도 지하철 버스 티머니',
      '쇼핑': '마트 쿠팡 다이소 스토어 백화점',
      '문화': '서점 영화 도서 문고 시네마',
    };
    for (final entry in rules.entries) {
      if (entry.value.split(' ').any(name.contains)) return entry.key;
    }
    return '기타';
  }
}

List<Expense> parseExpenses(List<int> bytes) {
  final rows = csv.decode(utf8.decode(bytes));
  if (rows.length < 2 || rows.length > 5001) throw const FormatException();
  final header = rows.first.map((v) => v.toString().trim()).toList();
  int index(List<String> keys) {
    final i = header.indexWhere(keys.contains);
    if (i < 0) throw const FormatException();
    return i;
  }

  final d = index(['날짜', '거래일자', 'date']),
      n = index(['가맹점', '가맹점명', 'name']),
      a = index(['금액', '이용금액', 'amount']);
  return rows.skip(1).map((row) {
    if (row.length != header.length) throw const FormatException();
    String value(int i) => row[i].toString().trim();
    final date = value(d).replaceAll('/', '-').replaceAll('.', '-');
    final parsed = DateTime.tryParse(date);
    final name = value(n);
    final raw = value(a).replaceFirst(RegExp(r'원$'), '').trim();
    if (!RegExp(r'^(\d+|\d{1,3}(,\d{3})+)$').hasMatch(raw)) {
      throw const FormatException();
    }
    final amount = int.parse(raw.replaceAll(',', ''));
    if (parsed == null ||
        parsed.year < 1 ||
        parsed.toIso8601String().split('T').first != date ||
        name.isEmpty ||
        name.length > 100 ||
        amount <= 0 ||
        amount > 1000000000000) {
      throw const FormatException();
    }
    return Expense(date, name, amount);
  }).toList();
}
