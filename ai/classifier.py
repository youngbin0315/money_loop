from pathlib import Path
from functools import lru_cache
import csv
from sklearn.pipeline import make_pipeline
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression

ROOT = Path(__file__).resolve().parent
MODEL = ROOT / 'models' / 'electra'
RULES = {
    '식비': '식당 김밥 치킨 버거 국밥 피자 분식',
    '카페': '카페 커피 스타벅스 이디야 투썸',
    '교통': '택시 철도 지하철 버스 티머니',
    '쇼핑': '마트 쿠팡 다이소 스토어 백화점',
    '문화': '서점 영화 도서 문고 시네마',
    '구독': '넷플릭스 유튜브 멜론 스포티파이',
}

def rule(name):
    return next((label for label, keys in RULES.items()
                 if any(k in name for k in keys.split())), '기타')

def dataset(split):
    with (ROOT / 'dataset' / 'shops.csv').open(encoding='utf-8-sig') as f:
        return list(zip(*[(r['name'], r['label']) for r in csv.DictReader(f)
                           if r['split'] == split]))

@lru_cache
def baseline():
    return make_pipeline(TfidfVectorizer(analyzer='char', ngram_range=(1, 3)),
                         LogisticRegression()).fit(*dataset('train'))

@lru_cache
def load():
    from transformers import AutoModelForSequenceClassification, AutoTokenizer
    return AutoTokenizer.from_pretrained(MODEL), AutoModelForSequenceClassification.from_pretrained(MODEL).eval()

def predict(names, use_model=True):
    if not use_model or not MODEL.exists():
        return '규칙 + TF-IDF', [rule(n) if rule(n) != '기타' or x.nnz == 0
                               else str(baseline()[1].predict(x)[0])
                               for n, x in zip(names, baseline()[0].transform(names))]
    import torch
    tokenizer, model = load()
    labels = []
    with torch.inference_mode():
        for i in range(0, len(names), 64):
            inputs = tokenizer(names[i:i+64], padding=True, truncation=True, max_length=48, return_tensors='pt')
            labels.extend(model.config.id2label[j] for j in model(**inputs).logits.argmax(1).tolist())
    return 'KoELECTRA', labels
