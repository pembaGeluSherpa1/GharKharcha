import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';

import 'providers/auth_provider.dart';
import 'providers/expense_provider.dart';
import 'providers/household_provider.dart';
import 'providers/insight_provider.dart';
import 'screens/auth/login_screen.dart';
import 'screens/home/home_shell.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {}
  runApp(const GharKharchaApp());
}

class GharKharchaApp extends StatelessWidget {
  const GharKharchaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => AuthProvider()..restoreSession(),
        ),
        ChangeNotifierProvider(
          create: (ctx) => ExpenseProvider(
            tokenProvider: () async => ctx.read<AuthProvider>().accessToken,
          )..initialLoad(),
        ),
        ChangeNotifierProvider(
          create: (ctx) => HouseholdProvider(
            tokenProvider: () async => ctx.read<AuthProvider>().accessToken,
          )..loadAll(),
        ),
        ChangeNotifierProvider(
          create: (ctx) => InsightProvider(
            tokenProvider: () async => ctx.read<AuthProvider>().accessToken,
          ),
        ),
      ],
      child: MaterialApp(
        title: 'GharKharcha',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: const _AuthGate(),
      ),
    );
  }
}

class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (auth.isLoading && !auth.isAuthenticated && auth.error == null && auth.accessToken == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return auth.isAuthenticated ? const HomeShell() : const LoginScreen();
  }
}
