from unittest import TestCase
from unittest.mock import patch
from fastapi.testclient import TestClient
from backend.main import app
from backend.analysis import simulation

class AnalysisTest(TestCase):
    def test_api(self):
        client = TestClient(app)
        rows = [dict(date=f'2026-{i:02}-01',name='서울커피',amount=4500) for i in range(1,12)]
        rows.append(dict(date='2026-11-23',name='마트',amount=500000))
        res = client.post('/analyze',json={'items':rows})
        self.assertEqual(res.status_code,200)
        data = res.json()
        self.assertEqual(len(data['labels']),12)
        self.assertEqual(sum(data['totals'].values()),549500)
        self.assertFalse(any('정기' in x for x in data['alerts']))
        self.assertTrue(any('고액' in x for x in data['anomalies']))
        self.assertEqual(client.post('/analyze',json={'items':[]}).status_code,422)

    def test_simulation(self):
        peers = [dict(month='2026-03',group='20대',won='90',source='테스트')]
        returns = [dict(month=f'2025-0{i}',deposit='0.01',bond='0',etf='0',source='테스트') for i in range(1,5)]
        with patch('backend.analysis.source',side_effect=[peers,returns]):
            notes = simulation({'2026-01':100,'2026-02':100,'2026-03':100},'20대')
        self.assertIn('+10원',notes[0])
        self.assertIn('2.01%',notes[-1])

    def test_demo_and_privacy(self):
        client = TestClient(app)
        rows = [dict(date=f'2026-{i:02}-01',name='비공개가맹점',amount=4500) for i in (9,10,11)]
        with patch.dict('os.environ', GEMINI_API_KEY='fake'), patch('backend.main.httpx.post') as post:
            post.return_value.raise_for_status.return_value.json.return_value = {
                'candidates':[{'content':{'parts':[{'text':'점검 결과'}]}}]}
            data = client.post('/analyze',json=dict(items=rows,group='20대',demo=True,gemini=True)).json()
            self.assertNotIn('비공개가맹점',str(post.call_args))
            self.assertEqual(data['report'],'점검 결과')
            self.assertIn('직전 달',data['insight'])
            self.assertIn('가상',data['notes'][0])
            self.assertIn('누적',data['notes'][-1])

    def test_flash_response(self):
        from backend.main import add_gemini_report
        with patch.dict('os.environ', GEMINI_API_KEY='fake', GEMINI_MODEL='other'), patch('backend.main.httpx.post') as post:
            post.return_value.raise_for_status.return_value.json.return_value = {
                'modelVersion': 'example-version',
                'candidates': [{'content': {'parts': [
                    {'thought': True, 'text': '제외'}, {'text': '첫'}, {'text': ' 문장'}]}}]}
            data = {'totals': {'카페': 4000}}
            add_gemini_report(data)
            self.assertTrue(post.call_args.args[0].endswith('/gemini-3.5-flash-lite:generateContent'))
            self.assertEqual(data['report'], '첫 문장')

    def test_flash_error(self):
        import httpx
        from backend.main import add_gemini_report
        with patch.dict('os.environ', GEMINI_API_KEY='fake'), patch('backend.main.httpx.post') as post:
            for code in (400, 401, 403, 404, 429, 503):
                post.return_value = httpx.Response(code, request=httpx.Request('POST', 'https://example.org'), text='secret')
                data = {'totals': {}}
                add_gemini_report(data)
                self.assertIn(str(code), data['report'])
                self.assertNotIn('secret', data['report'])

    def test_subscription_services(self):
        rows = [dict(date=f'2026-{month:02}-03',name=name,amount=price)
                for name in ('동네식당','김밥집','넷플릭스','OPENAI *CHATGPT SUBSCR','OPENAI API','멜론카페','Google AI Pro')
                for month,price in [(1,10000),(2,10500)]]
        data = TestClient(app).post('/analyze', json={'items':rows}).json()
        alerts = [x for x in data['alerts'] if '정기 구독' in x]
        self.assertEqual(len(alerts),3)
        for service in ('넷플릭스','ChatGPT','Gemini'):
            self.assertTrue(any(service in x for x in alerts))

    def test_only_known_subscriptions(self):
        from backend.main import add_gemini_report
        with patch.dict('os.environ', GEMINI_API_KEY='fake'), patch('backend.main.httpx.post') as post:
            post.return_value.raise_for_status.return_value.json.return_value = {
                'candidates':[{'content':{'parts':[{'text':'{"keep":["넷플릭스","식당"],"report":"점검"}'}]}}]}
            data = dict(totals={},summary='',alerts=['정기 구독 후보 · 넷플릭스 1원 · 날짜','정기 구독 후보 · 티빙 1원 · 날짜'])
            add_gemini_report(data)
            self.assertEqual(data['alerts'],['정기 구독 후보 · 넷플릭스 1원 · 날짜'])
            self.assertTrue(data['verified'])
