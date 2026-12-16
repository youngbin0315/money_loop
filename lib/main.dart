import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';

void main() {
  runApp(const MoneyLoopApp());
}

class MoneyLoopApp extends StatelessWidget {
  const MoneyLoopApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '머니루프',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xff2166ed),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xfff3f5f8),
      ),
      home: const HomeScreen(),
    );
  }
}
