import 'dart:async';

import 'package:flutter/material.dart';
import 'package:penpal/pages/chat_list_page.dart';
import 'package:penpal/pages/register_page.dart';
import 'package:penpal/pages/splash_page.dart';
import 'package:penpal/utils/constants.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: const String.fromEnvironment('SUPABASE_URL'),
    publishableKey: const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  );
  runApp(const PenpalApp());
}

class const PenpalApp({super.key}) extends StatefulWidget {
  @override
  State<PenpalApp> createState() => _PenpalAppState();
}

class _PenpalAppState extends State<PenpalApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final StreamSubscription<AuthState> _authSubscription;

  @override
  void initState() {
    super.initState();
    _authSubscription = supabase.auth.onAuthStateChange.listen((data) {
      final route = switch (data.event) {
        .initialSession when data.session == null => RegisterPage.route(),
        .initialSession || .signedIn => ChatListPage.route(),
        .signedOut => RegisterPage.route(),
        _ => null,
      };
      if (route != null) {
        _navigatorKey.currentState?.pushAndRemoveUntil(route, (route) => false);
      }
    });
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      title: 'Penpal',
      theme: appTheme,
      home: const SplashPage(),
    );
  }
}
