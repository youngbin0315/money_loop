import csv
import re
import unicodedata
from datetime import datetime
import math
from collections import defaultdict
from statistics import mean, pstdev, median
from pathlib import Path
from sklearn.ensemble import IsolationForest
import os
from ai.classifier import predict

DATA = Path(__file__).parent

def source(name):
    path = DATA / name
    if not path.exists():
        return []
    with path.open(encoding='utf-8-sig') as f:
        return list(csv.DictReader(f))

def month_id(value):
    date = datetime.strptime(value, '%Y-%m')
    return date.year*12 + date.month

def simulation(months, group, demo=False):
    notes = []
    latest = max(months)
    for row in source('peers.csv'):
        if group and row['group'] == group and row['month'] == latest and row['source']:
            avg = int(row['won'])
            notes.append(f"{latest} {group} 월평균 {avg:,}원 대비 {months[latest]-avg:+,}원 · {row['source']}")
            break
    if group and not notes:
        notes.append(f'{latest} {group}의 비교 자료가 없습니다.')
    if len(months) < 3:
        return notes + ['모의 배분에는 지출이 기록된 3개월 이상이 필요합니다.']
    totals = list(months.values())
    score = round(100 * max(0, 1 - pstdev(totals) / mean(totals)))
    notes.append(f'지출 안정성 {score}/100 · 월별 지출 변동계수 기준')
    rows = source('demo_returns.csv' if demo else 'returns.csv')
    if len(rows) < 4:
        return notes + ['과거 수익률 자료 부족']
    rows.sort(key=lambda r:r['month'])
    if any(month_id(b['month']) - month_id(a['month']) != 1 for a,b in zip(rows,rows[1:])) or not all(r['source'] for r in rows):
        raise ValueError()
    series = [[float(r[k]) for k in ('deposit','bond','etf')] for r in rows]
    if any(not math.isfinite(x) or not -1 <= x <= 10 for xs in series for x in xs):
        raise ValueError()
    cut = len(series)//2
    def returns(w):
        return [sum(a*b for a,b in zip(w,xs))/10 for xs in series]
    def utility(w):
        train = returns(w)[:cut]
        return mean(train) - (11-score/10)*pstdev(train)**2
    weights = max(((i,j,10-i-j) for i in range(11) for j in range(11-i)), key=utility)
    result = math.prod(1+x for x in returns(weights)[cut:])-1
    notes.append('교육용 모의 배분 · 예금/채권/ETF ' + '/'.join(f'{x*10}%' for x in weights))
    notes.append(f"{rows[cut]['month']}~{rows[-1]['month']} 누적 {result:.2%} · 월별 재조정, 비용 제외 · " +
                 ', '.join(sorted(set(r['source'] for r in rows))))
    return notes

SERVICES = {
  "넷플릭스": [
    "넷플릭스",
    "netflix"
  ],
  "디즈니+": [
    "디즈니플러스",
    "디즈니+",
    "disneyplus",
    "disney+"
  ],
  "티빙": [
    "티빙",
    "tving"
  ],
  "웨이브": [
    "wavve",
    "웨이브구독",
    "웨이브이용권"
  ],
  "쿠팡플레이": [
    "쿠팡플레이",
    "coupangplay"
  ],
  "유튜브 프리미엄": [
    "유튜브프리미엄",
    "youtubepremium",
    "유튜브뮤직",
    "youtubemusic"
  ],
  "왓챠": [
    "왓챠",
    "watcha"
  ],
  "스포티파이": [
    "스포티파이",
    "spotify"
  ],
  "멜론": [
    "멜론이용권",
    "멜론정기",
    "melonmusic"
  ],
  "ChatGPT": [
    "chatgpt",
    "챗지피티",
    "챗gpt",
    "openaisubscription",
    "openai구독"
  ],
  "Claude": [
    "claudeai",
    "claudepro",
    "claudemax",
    "클로드프로",
    "클로드구독",
    "anthropicsubscription"
  ],
  "Gemini": [
    "geminiadvanced",
    "geminipro",
    "googleaipro",
    "googleaiultra",
    "제미나이구독",
    "제미나이프로"
  ],
  "Perplexity": [
    "perplexitypro",
    "퍼플렉시티프로"
  ],
  "Copilot": [
    "copilotpro",
    "깃허브코파일럿",
    "githubcopilot"
  ]
}

def subscription(name):
    key = re.sub(r'[\W_]+', '', unicodedata.normalize('NFKC', name).lower().replace('+', 'plus'))
    if any(term in key for term in ('api','크레딧','credits','식당','카페','커피','치킨','피자','김밥','분식','버거','국밥','음식점','베이커리','cafe','coffee')):
        return None
    if key in ('웨이브','멜론','claude','클로드','gemini','제미나이','openai','anthropic'):
        return {'웨이브':'웨이브','멜론':'멜론','claude':'Claude','클로드':'Claude','gemini':'Gemini','제미나이':'Gemini','openai':'ChatGPT','anthropic':'Claude'}[key]
    return next((service for service, aliases in SERVICES.items()
                 if any(alias.replace('+','plus') in key for alias in aliases)), None)


def analyze(items, group, demo=False):
    model, labels = predict([r.name for r in items], use_model=os.getenv('CLASSIFIER') == 'electra')
    dates, months, categories = defaultdict(set), defaultdict(int), defaultdict(int)
    for i, r in enumerate(items):
        service = subscription(r.name)
        if service:
            labels[i] = '구독'
            dates[service].add((r.date, r.amount))
        label = labels[i]
        months[r.date.isoformat()[:7]] += r.amount
        categories[label] += r.amount
    alerts = []
    for name, payments in dates.items():
        ordered = sorted(payments)
        for (date, amount), (prev, old) in zip(reversed(ordered[1:]), reversed(ordered[:-1])):
            if (date.year*12 + date.month - prev.year*12 - prev.month == 1
                    and 26 <= (date-prev).days <= 35 and abs(amount-old)*10 <= old):
                alerts.append(f'정기 구독 후보 · {name} {amount:,}원 · {prev} → {date}')
                break
    anomalies = []
    if len(items) >= 10:
        typical = median(r.amount for r in items)
        features = [[math.log(r.amount), r.date.weekday()] for r in items]
        flags = IsolationForest(random_state=42).fit_predict(features)
        anomalies.extend(f'고액 지출 확인 · {r.date} {r.name} {r.amount:,}원'
                      for r, flag in zip(items, flags) if flag == -1 and r.amount > 2*typical)
    try:
        notes = simulation(months, group, demo)
    except (KeyError, ValueError, OverflowError):
        notes = ['비교 자료 형식을 확인하세요.']
    if demo:
        notes.insert(0, '시연 전용 · 모의 수익률은 가상 자료입니다.')
    totals = sum(months.values())
    top = max(categories, key=categories.get)
    latest = max(months)
    report = [f'{len(items)}건 중 {top} 지출이 {categories[top]:,}원으로 전체의 {categories[top]/totals:.1%}예요.',
              f'가장 최근 달인 {latest}에 {months[latest]:,}원을 썼어요.']
    keys = sorted(months)
    if len(keys)>1 and month_id(latest)-month_id(keys[-2]) == 1:
        delta = months[latest]-months[keys[-2]]
        report.append(f'직전 달 기록과의 차이는 {delta:+,}원이에요. 두 달 모두 한 달치 내역인지 확인해 주세요.')
    if len(items)<10:
        report.append('고액 이상치 검사는 거래 10건부터 시작해요.')
    report.append('정기적으로 이용 중인 서비스를 점검해 보세요.' if alerts else f'{top}에서 반복되는 지출이 있는지 살펴보세요.')
    return dict(insight='\n'.join(report), model=model, labels=labels, anomalies=anomalies, alerts=alerts, notes=notes,
                summary=f'전체 {sum(months.values()):,}원 · 최다 지출 {max(categories,key=categories.get)} · 확인할 항목 {len(alerts)}건',
                totals=dict(categories))
