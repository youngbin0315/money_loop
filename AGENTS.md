# 머니루프(MoneyLoop)

대학교 딥러닝 수업 과제로 개발하는 Flutter 기반 AI 소비 관리 앱이다. Windows에서 개발하며 Android를 우선 지원한다.

## 개발 계획

1. CSV 거래내역 업로드와 한국어 가맹점명 기반 소비 카테고리 자동 분류를 구현한다.
2. KoELECTRA-Small을 직접 파인튜닝하고 동일한 평가 데이터로 규칙 기반, TF-IDF, 딥러닝 모델의 성능을 비교한다.
3. 소비 분석 대시보드와 차트를 만들고 Isolation Forest로 이상 소비를 탐지한다.
4. FastAPI 백엔드를 구축하고 Gemini API로 소비 분석 리포트를 생성한다.
5. AI 에이전트와 Firebase 푸시 알림을 연동한다.

## 폴더 구성

- lib/models, lib/screens, lib/services, lib/widgets에 각각 데이터 모델, 화면, 서비스, 공통 위젯을 둔다.
- backend에는 FastAPI 서버를 둔다.
- ai/dataset, ai/training, ai/evaluation, ai/models에 각각 데이터셋, 학습 코드, 평가 코드, 모델을 둔다.
- sample_data에는 예시 데이터, docs에는 문서, test에는 Flutter 테스트를 둔다.

## 개발 규칙

- 모든 설명은 한국어로 작성한다.
- 무료 오픈소스 기술을 우선 사용한다.
- 정상 작동하는 기존 코드는 최대한 유지한다.
- API 키는 환경변수로 관리하고 저장소에 커밋하지 않는다.
- 실제로 측정하지 않은 모델 성능 수치를 만들지 않는다.
- Computer Use 없이 파일과 터미널을 직접 제어하는 방식을 우선한다.
- 토큰 절약을 위해 불필요한 설명과 반복적인 파일 분석을 최소화한다.
- 작업 완료 후 변경 사항과 테스트 결과를 간결하게 보고한다.
