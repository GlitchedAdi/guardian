import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/admin/presentation/admin_dashboard.dart';
import '../../features/splash/presentation/splash_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/protected/presentation/protected_home_screen.dart';
import '../../features/family/presentation/create_invitation_screen.dart';
import '../../features/family/presentation/invitation_review_screen.dart';
import '../../features/family/presentation/join_invitation_screen.dart';

class AppRouter {
  const AppRouter._();

  static const String splashPath = '/';
  static const String loginPath = '/login';
  static const String registerPath = '/register';
  static const String forgotPasswordPath = '/forgot-password';
  static const String adminPath = '/admin';
  static const String userPath = '/user';
  static const String protectedPath = '/protected';
  static const String familyInvitePath = '/family/invite';
  static const String familyJoinPath = '/family/join';
  static const String familyInvitationPath = '/family/invitation/:id';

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
        path: registerPath,
        name: 'register',
        builder: (BuildContext context, GoRouterState state) {
          return const RegisterScreen();
        },
      ),
      GoRoute(
        path: forgotPasswordPath,
        name: 'forgot-password',
        builder: (BuildContext context, GoRouterState state) {
          return const ForgotPasswordScreen();
        },
      ),
      GoRoute(
        path: adminPath,
        name: 'admin',
        builder: (BuildContext context, GoRouterState state) {
          return const AdminDashboard();
        },
      ),
      GoRoute(
        path: userPath,
        name: 'user',
        builder: (BuildContext context, GoRouterState state) {
          return const DashboardScreen();
        },
      ),
      GoRoute(
        path: protectedPath,
        name: 'protected',
        builder: (BuildContext context, GoRouterState state) {
          return const ProtectedHomeScreen();
        },
      ),
      // Family invitations (Phase 12). The code is never part of a URL.
      GoRoute(
        path: familyInvitePath,
        name: 'family-invite',
        builder: (BuildContext context, GoRouterState state) {
          return const CreateInvitationScreen();
        },
      ),
      GoRoute(
        path: familyJoinPath,
        name: 'family-join',
        builder: (BuildContext context, GoRouterState state) {
          return const JoinInvitationScreen();
        },
      ),
      GoRoute(
        path: familyInvitationPath,
        name: 'family-invitation',
        builder: (BuildContext context, GoRouterState state) {
          return InvitationReviewScreen(relationshipId: state.pathParameters['id']!);
        },
      ),
    ],
  );
}
