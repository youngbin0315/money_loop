import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../models/expense.dart';

const endpoint = String.fromEnvironment(
  'SERVER_URL',
  defaultValue: 'http://10.0.2.2:8000',
);

Future<String> register() async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
        appId: String.fromEnvironment('FIREBASE_APP_ID'),
        messagingSenderId: String.fromEnvironment('FIREBASE_SENDER_ID'),
        projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
      ),
    );
  }
  final messaging = FirebaseMessaging.instance;
  final settings = await messaging.requestPermission();
  if (settings.authorizationStatus != AuthorizationStatus.authorized) {
    throw StateError('알림 권한이 필요합니다.');
  }
  // 서버의 Firebase Admin 전송 대상은 기존 FCM 등록 토큰이다.
  // ignore: deprecated_member_use
  final token = await messaging.getToken();
  if (token == null) throw StateError('알림 등록 실패');
  return token;
}

Future<Map<String, dynamic>> analyze(
  List<Expense> items,
  String group,
  bool gemini,
  bool push,
) async {
  final uri = Uri.parse('$endpoint/analyze');
  if (uri.scheme != 'https' &&
      !['localhost', '127.0.0.1', '10.0.2.2'].contains(uri.host)) {
    throw StateError('HTTPS 서버가 필요합니다.');
  }
  final response = await http
      .post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: utf8.encode(
          jsonEncode({
            'items': items,
            'group': group,

            'gemini': gemini,
            'token': push ? await register() : '',
          }),
        ),
      )
      .timeout(const Duration(seconds: 60));
  if (response.statusCode != 200) throw const FormatException();
  return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
}
