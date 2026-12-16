import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'state/billing.dart';
import 'state/room_controller.dart';
import 'state/session.dart';
import 'theme.dart';
import 'screens/login_screen.dart';
import 'screens/shell.dart';
import 'widgets/broadcast_bar.dart';

final appNavigator = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final session = Session()..restore();
  Billing.instance.start(session);
  openRoomFromBar = (ctx, rid) => openRoom(ctx, rid);
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: session),
      ChangeNotifierProvider(create: (_) => RoomController(session)),
    ],
    child: const GupshupApp(),
  ));
}

class GupshupApp extends StatelessWidget {
  const GupshupApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pizzu Voice Chat',
      debugShowCheckedModeBanner: false,
      navigatorKey: appNavigator,
      // the announcement bar floats above every screen
      builder: (context, child) => BroadcastHost(navigator: appNavigator, child: child ?? const SizedBox()),
      scaffoldMessengerKey: Billing.instance.messenger,
      theme: buildTheme(),
      home: Consumer<Session>(
        builder: (_, s, __) {
          if (!s.ready) return const SplashView();
          return s.loggedIn ? const Shell() : const LoginScreen();
        },
      ),
    );
  }
}


/// Full-screen splash art shown while the saved session loads.
class SplashView extends StatelessWidget {
  const SplashView({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF12061C),
        body: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/brand/splash.webp', fit: BoxFit.cover),
          const Align(
            alignment: Alignment(0, 0.86),
            child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFFF5C451))),
          ),
        ]),
      );
}
