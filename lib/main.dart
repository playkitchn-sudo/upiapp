import 'package:material_ui/material_ui.dart';

import 'spike/home_screen.dart';

void main() {
  runApp(const UpiSpendTrackerApp());
}

class UpiSpendTrackerApp extends StatelessWidget {
  const UpiSpendTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UPI Spend Tracker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF2E7D32)),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xFF2E7D32),
        brightness: Brightness.dark,
      ),
      home: const SpikeHomeScreen(),
    );
  }
}
