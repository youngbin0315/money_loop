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
    prompt = '분류별 원화 합계만 근거로 한국어 소비 리포트를 작성하세요. 한 줄씩 핵심 패턴, 실천 가능한 점검 행동, 스스로 답할 질문을 제시하세요. 기간, 소득, 또래, 자산은 추정하지 말고 투자 조언과 마크다운은 제외하세요. 자료  '+str(data['totals'])
    candidates = [line.split(' · ')[1].rsplit(' ', 1)[0] for line in data.get('alerts', [])]
    body = {}
    if candidates:
        prompt += (' 다음 목록에서 OTT, AI, 음악 등 디지털 구독만 남기고 식당, 생활비, 일회성 결제는 제외하세요. '
                   'report에는 소비 리포트, keep에는 유지할 서비스명만 정확히 입력하세요. ' + json.dumps(candidates, ensure_ascii=False))
        body['generationConfig'] = {
            'responseMimeType':'application/json',
            'responseSchema':{'type':'OBJECT','required':['report','keep'],'properties':{
                'report':{'type':'STRING'},'keep':{'type':'ARRAY','items':{'type':'STRING'}}}}}
    try:
        response = httpx.post(
            f'https://generativelanguage.googleapis.com/v1beta/models/{GEMINI_MODEL}:generateContent',
            headers={'x-goog-api-key': key},
            timeout=httpx.Timeout(30, connect=8),
            json={**body, 'contents': [{'role': 'user', 'parts': [{'text': prompt}]}]},
        )
        payload = response.raise_for_status().json()
        parts = payload['candidates'][0]['content']['parts']
        answer = ''.join(part['text'] for part in parts
                         if isinstance(part, dict) and not part.get('thought')
                         and isinstance(part.get('text'), str)).strip()
        if not answer:
            raise ValueError()
        if candidates:
            parsed = json.loads(answer)
            keep = parsed['keep']
            answer = parsed['report']
            if not isinstance(keep, list) or not isinstance(answer, str) or not answer.strip():
                raise ValueError()
            data['alerts'] = [line for line, name in zip(data['alerts'], candidates) if name in keep]
            data['summary'] = data['summary'].split(' · 확인할 항목')[0] + f" · 구독 후보 {len(data['alerts'])}건"
            data['verified'] = True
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
