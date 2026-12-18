import 'package:flutter/material.dart';
import 'api.dart';
import 'theme.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';

final navKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Api.load();
  Api.onUnauthorized = () {
    navKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const LoginScreen()), (r) => false);
  };
  runApp(const KavineshApp());
}

class KavineshApp extends StatelessWidget {
  const KavineshApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Kavinesh Polymers',
        navigatorKey: navKey,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: Api.loggedIn ? const HomeScreen() : const LoginScreen(),
      );
}
