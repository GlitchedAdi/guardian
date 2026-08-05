import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/login_screen.dart';
import '../../features/splash/presentation/splash_screen.dart';

class AppRouter {
  const AppRouter._();

  static const String splashPath = '/';
  static const String loginPath = '/login';
  static const String adminPath = '/admin';
  static const String userPath = '/user';

  static final GlobalKey<NavigatorState> _rootNavigatorKey =
      GlobalKey<NavigatorState>(debugLabel: 'rootNavigator');

  static final GoRouter router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: splashPath,
    routes: <RouteBase>[
      GoRoute(
        path: splashPath,
        name: 'splash',
        builder: (BuildContext context, GoRouterState state) {
          return const SplashScreen();
        },
      ),
      GoRoute(
        path: loginPath,
        name: 'login',
        builder: (BuildContext context, GoRouterState state) {
          return const LoginScreen();
        },
      ),
      GoRoute(
        path: adminPath,
        name: 'admin',
        builder: (BuildContext context, GoRouterState state) {
          return const _RoutePlaceholderPage(title: 'Admin');
        },
      ),
      GoRoute(
        path: userPath,
        name: 'user',
        builder: (BuildContext context, GoRouterState state) {
          return const _RoutePlaceholderPage(title: 'User');
        },
      ),
    ],
  );
}

class _RoutePlaceholderPage extends StatelessWidget {
  const _RoutePlaceholderPage({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Text('$title Placeholder'),
      ),
    );
  }
}
