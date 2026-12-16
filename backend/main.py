import asyncio
import json
import os
import time
import hashlib
import datetime
from contextlib import asynccontextmanager
from threading import Lock
import httpx
from fastapi import FastAPI
from pydantic import BaseModel, Field
from backend.analysis import analyze

pending = {}
lock = Lock()

def tick():
    import firebase_admin
    from firebase_admin import messaging
    with lock:
        jobs = list(pending.items())
    for token, (created, count, sent, digest) in jobs:
        if time.time()-created > 86400:
            with lock:
                if pending.get(token) == (created,count,sent,digest):
                    pending.pop(token)
        elif count and not sent:
            try:
                try:
                    firebase_admin.get_app()
                except ValueError:
                    firebase_admin.initialize_app()
                messaging.send(messaging.Message(token=token, notification=messaging.Notification(
                    title='머니루프', body='확인할 소비 내역이 있습니다. 거래내역을 다시 살펴보세요.')))
                with lock:
                    if pending.get(token) == (created,count,sent,digest):
                        pending[token] = (created,count,True,digest)
            except Exception:
                print('푸시 전송 실패. 인증 설정과 기기 토큰을 확인하세요.')

async def worker():
    while True:
        await asyncio.sleep(60)
        await asyncio.to_thread(tick)

@asynccontextmanager
async def lifespan(app):
    task = asyncio.create_task(worker())
    try:
        yield
    finally:
        task.cancel()

app = FastAPI(lifespan=lifespan)

class Item(BaseModel):
    name: str = Field(min_length=1,max_length=100)
    amount: int = Field(gt=0,le=10**12)
    date: datetime.date

class Request(BaseModel):
    items: list[Item] = Field(min_length=1,max_length=5000)
    group: str = Field(default='',max_length=30)
    token: str = Field(default='',max_length=4096)
    gemini: bool = False
    demo: bool = False

GEMINI_MODEL = 'gemini-3.5-flash-lite'


def add_gemini_report(data):
    key = os.getenv('GEMINI_API_KEY', '').strip()
    data['requested_model'] = GEMINI_MODEL
    if not key:
        data['report'] = '설정에서 서버 API 키를 확인해 주세요.'
        return
    prompt = (
        '한국어 소비 코치로서 다음 원 단위 카테고리 합계만 사용하세요. '
        '세 문단으로 짧게 쓰세요. 첫째, 큰 항목 두 개를 비교해 의미를 설명하세요. '
        '둘째, 가장 큰 항목에 맞춰 이번 주 실행할 구체적 행동 하나를 제안하세요. '
        '셋째, 일회성인지 반복 지출인지 확인할 질문 하나를 쓰세요. '
        '항목이 하나면 비교를 생략하세요. 소득, 기간, 횟수나 결제 이유를 지어내지 마세요. '
        '불필요한 제목, 마크다운, 투자 조언, 구독 판정은 제외하세요. '
        + json.dumps(data['totals'], ensure_ascii=False))
    try:
        response = httpx.post(
            f'https://generativelanguage.googleapis.com/v1beta/models/{GEMINI_MODEL}:generateContent',
            headers={'x-goog-api-key': key},
            timeout=httpx.Timeout(30, connect=8),
            json={ 'contents': [{'role': 'user', 'parts': [{'text': prompt}]}]},
        )
        payload = response.raise_for_status().json()
        parts = payload['candidates'][0]['content']['parts']
        answer = ''.join(part['text'] for part in parts
                         if isinstance(part, dict) and not part.get('thought')
                         and isinstance(part.get('text'), str)).strip()
        if not answer:
            raise ValueError()
        version = payload.get('modelVersion')
        if isinstance(version, str) and version:
            data['response_model'] = version

        data['report'] = answer
    except httpx.HTTPStatusError as exc:
        status = exc.response.status_code
        reason = {
            400: '키 또는 요청 형식을 확인하세요.',
            401: 'API 키 인증에 실패했어요.',
            403: '프로젝트의 API 사용 권한과 키 제한을 확인하세요.',
            404: '요청 모델의 제공 여부를 확인하세요.',
            429: '사용량 한도나 요청 빈도를 확인하세요.',
        }.get(status, 'Google 서비스 오류입니다.' if status >= 500 else '요청이 거부됐어요.')
        data['report'] = f'분석 오류 {status} · {reason}'
    except httpx.TimeoutException:
        data['report'] = '분석 응답 시간이 초과됐어요.'
    except httpx.RequestError:
        data['report'] = '서버에서 외부 서비스에 연결하지 못했어요.'
    except (ValueError, KeyError, IndexError, TypeError, AttributeError):
        data['report'] = '분석 응답에서 표시할 본문을 찾지 못했어요.'


@app.post('/analyze')
def run(req: Request):
    data = analyze(req.items,req.group,req.demo)
    if req.gemini:
        add_gemini_report(data)
    if req.token:
        data['push'] = '서버 인증 정보 없음'
        if os.getenv('GOOGLE_APPLICATION_CREDENTIALS'):
            digest = hashlib.sha256(str(data['alerts']).encode()).digest()
            with lock:
                if req.token not in pending or pending[req.token][3] != digest:
                    pending[req.token] = (time.time(),len(data['alerts']),False,digest)
            data['push'] = '확인 항목이 있으면 1분 간격으로 발송 여부를 확인합니다.'
    return data
