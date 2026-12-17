# 머니루프 실행

프로젝트 루트에서 PowerShell을 사용한다.

```powershell
flutter pub get
python -m venv .venv
.\.venv\Scripts\python -m pip install -r backend/requirements.txt
.\.venv\Scripts\python -m ai.training.train
.\.venv\Scripts\python -m ai.evaluation.compare
.\.venv\Scripts\python -m unittest backend.test_analysis
.\.venv\Scripts\python -m uvicorn backend.main:app --host 127.0.0.1 --port 8000
```

두 번째 터미널에서 flutter test와 flutter run을 실행한다. Android 에뮬레이터의 다운로드 폴더에 sample_data/months.csv를 복사하고 앱에서 불러온다. 날짜는 YYYY-MM-DD, 가맹점은 최대 100자, 금액은 지출만 양의 원 단위로 기록한다. UTF-8 파일 1~5000건을 지원한다. 기간 필터는 차트와 목록에만 적용한다.

학습은 최초에 Hugging Face에서 체크포인트를 받는다. 모델 폴더가 없으면 서버는 규칙과 문자 TF-IDF를 사용한다. 학습 후 서버를 재시작한다. ai/dataset/shops.csv의 예시 126건은 작동 점검용이다. 실제 성능 검증에는 가맹점과 브랜드가 겹치지 않는 별도 실측 자료가 필요하다. 모델 출력은 ai/models/electra에 저장한다.

## 서버 설정

개발용 단일 프로세스이며 인증이 없어서 외부에 공개하지 않는다. 에뮬레이터는 디버그에서 http://10.0.2.2:8000을 사용한다. 다른 서버는 flutter run --dart-define=SERVER_URL=https://호스트 형식으로 지정한다. 실제 거래는 신뢰하는 서버에만 보낸다.

- 서버 환경변수 GEMINI_API_KEY를 설정하거나 기존 서버 종료 후 .\.venv\Scripts\python.exe -m backend.start_gemini 를 실행한다. 요청 모델은 gemini-3.5-flash-lite로 고정한다. Google이 다른 모델로 자동 연결할 수 있으므로 응답의 modelVersion이 제공되면 설정 탭에서 확인한다. 사용자가 동의하면 카테고리별 합계와 구독 후보 서비스명만 전송한다.
- Firebase 프로젝트에 com.example.money_loop를 등록한다. 앱 실행 시 --dart-define=변수명=값 옵션으로 FIREBASE_API_KEY, FIREBASE_APP_ID, FIREBASE_SENDER_ID, FIREBASE_PROJECT_ID를 각각 전달한다. 서비스 계정 파일은 저장소 밖에 두고 서버 환경변수 GOOGLE_APPLICATION_CREDENTIALS에 절대 경로를 지정한다.
- 푸시는 분석 시 동의한 건만 대상으로 서버가 60초마다 확인한다. 백그라운드 수신을 확인한다. 서버 메모리에 토큰과 건수, 알림 해시를 보관하고 24시간 후 다음 점검에서 삭제한다. 재시작하면 사라진다. 새 거래는 CSV를 다시 업로드해야 한다.
- API는 POST /analyze이며 /docs에서 JSON 입력 예시를 확인한다. 10건 이상에서 Isolation Forest가 이상치로 분류하고 금액이 중앙값의 두 배를 초과하면 서버 응답의 anomalies에 포함한다. 구독 서비스의 연속된 달 결제 간격이 26~35일이고 금액 차이가 10% 이내이면 정기 결제 후보로 본다.

## 선택 자료

서버에서 다음 UTF-8 CSV를 읽는다. 실제 통계나 시세는 포함하지 않는다.

- backend/peers.csv에는 month,group,won,source 열을 둔다. 통계청 등에서 같은 기준의 개인 월 소비액을 확보해 YYYY-MM, 10대 또는 20대 또는 30대, 정수 원, 출처 순으로 작성한다. 가구 평균과 개인 지출을 혼용하지 않는다. 최신 거래 월만 비교하며 일부 기간만 포함된 거래는 해석에 주의한다.
- backend/returns.csv에는 month,deposit,bond,etf,source 열을 둔다. 연속된 월별 YYYY-MM과 세 자산의 월 총수익률을 소수로 기록하고 출처를 적는다. 최소 4개월이 필요하다. 앞 절반에서 평균 수익률에서 위험 가중 분산을 뺀 값이 최대인 비율을 10% 단위로 찾고 이후 기간을 월별 재조정하여 복리 계산한다. 비용과 세금은 제외한다.
- 거래가 있는 3개월 이상에서 지출 안정성은 100 × max(0, 1 − 월 지출 표준편차 / 평균)으로 계산한다. 위험 가중치는 11 − 안정성 / 10이다. 수업용 가정이며 실제 투자 성향을 검증한 점수가 아니다.

## 분류기 선택과 측정 결과

기본 서버는 규칙과 TF-IDF를 결합한다. 학습한 모델을 사용하려면 서버 실행 전 PowerShell에서 $env:CLASSIFIER="electra" 를 지정한다. 평가 명령은 이 설정과 무관하게 학습된 모델을 비교한다.

최초 학습 42건과 예시 평가 14건에서 정확도와 Macro F1은 규칙 0.8571과 0.8095, TF-IDF 1.0000과 1.0000, KoELECTRA 0.2857과 0.2186이었다. 실제 거래에 일반화할 수 없는 소규모 합성 자료다.

## 개발 검증

sample_data의 합성 거래 파일은 자동 테스트와 수동 CSV 가져오기 점검용이며 앱에 번들로 포함하지 않는다. 내역 탭에서 가맹점 검색과 카테고리 필터를 함께 쓸 수 있다. 비교 기준은 [대학내일 조사](https://www.openads.co.kr/content/contentDetail?contsId=20343), [2017년 가계동향조사](https://mods.go.kr/boardDownload.es?bid=214&list_no=368157&seq=5), [2024년 1인 가구 지출](https://www.mods.go.kr/boardDownload.es?bid=10820&list_no=442130&seq=7)이다.

학습 예시를 112건으로 늘리고 같은 14건으로 다시 측정한 정확도 및 Macro F1은 규칙 0.8571과 0.8095, TF-IDF 1.0000과 1.0000, KoELECTRA 0.5000과 0.3921이다. 독립적인 실거래 평가가 필요하다.
