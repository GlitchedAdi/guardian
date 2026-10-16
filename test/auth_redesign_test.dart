import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/focus_ring.dart';
import 'package:guardian/features/auth/models/models.dart';
import 'package:guardian/features/auth/presentation/forgot_password_screen.dart';
import 'package:guardian/features/auth/presentation/login_screen.dart';
import 'package:guardian/features/auth/presentation/register_screen.dart';
import 'package:guardian/features/auth/presentation/widgets/widgets.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/auth/repositories/auth_repository.dart';

/// Auth calls never finish, so a request stays "in flight".
class _HangingAuthRepository implements AuthRepository {
  @override
  Stream<User?> authStateChanges() => const Stream<User?>.empty();
  @override
  Future<AppUser?> getCurrentUserProfile() async => null;
  @override
  Future<void> logout() async {}
  @override
  Future<AuthRouteTarget> resolveInitialRoute() async => AuthRouteTarget.login;
  @override
  Future<AuthRouteTarget> resolveRouteForCurrentUser() async => AuthRouteTarget.login;
  @override
  Future<void> registerWithEmailAndPassword(AuthRegistrationRequest request) =>
      Completer<void>().future;
  @override
  Future<void> sendPasswordResetEmail(String email) => Completer<void>().future;
  @override
  Future<void> signInWithEmailAndPassword(AuthCredentials credentials) =>
      Completer<void>().future;
}

/// Fails every request with the existing AuthFailure messages. Used with the
/// real AuthController, which keeps the failure in its AsyncValue state.
class _FailingAuthRepository extends _HangingAuthRepository {
  @override
  Future<void> signInWithEmailAndPassword(AuthCredentials credentials) async =>
      throw const AuthFailure('Incorrect password. Try again.');
  @override
  Future<void> registerWithEmailAndPassword(AuthRegistrationRequest request) async =>
      throw const AuthFailure('An account already exists for that email.');
  @override
  Future<void> sendPasswordResetEmail(String email) async =>
      throw const AuthFailure('No account found for that email.');
}

/// Same route names as AppRouter, with the real auth screens.
GoRouter _router(String initialLocation) => GoRouter(
      initialLocation: initialLocation,
      routes: <RouteBase>[
        GoRoute(path: '/login', name: 'login', builder: (_, _) => const LoginScreen()),
        GoRoute(path: '/register', name: 'register', builder: (_, _) => const RegisterScreen()),
        GoRoute(
          path: '/forgot-password',
          name: 'forgot-password',
          builder: (_, _) => const ForgotPasswordScreen(),
        ),
      ],
    );

Future<void> _pump(
  WidgetTester tester,
  String path, {
  double width = 390,
  double height = 844,
  double textScale = 1.0,
  bool failing = false,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          failing ? _FailingAuthRepository() : _HangingAuthRepository(),
        ),
      ],
      child: MaterialApp.router(
        theme: AppTheme.dark(),
        routerConfig: _router(path),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Each screen, its title, its last control, and its primary action.
const List<(String path, String title, String last, String action)> _screens =
    <(String, String, String, String)>[
  ('/login', 'Log in', 'Create account', 'Login'),
  ('/register', 'Create your account', 'Back to Login', 'Register'),
  ('/forgot-password', 'Reset your password', 'Back to Login', 'Send reset link'),
];

Finder _field(String label) => find.byWidgetPredicate(
      (Widget w) => w is TextField && w.decoration?.labelText == label,
    );

Finder _button(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((Widget w) => w is ButtonStyleButton),
    );

double _y(WidgetTester tester, Finder f) => tester.getTopLeft(f).dy;

void _expectTopToBottom(WidgetTester tester, List<Finder> finders) {
  for (int i = 0; i < finders.length - 1; i++) {
    expect(
      _y(tester, finders[i]),
      lessThan(_y(tester, finders[i + 1])),
      reason: '${finders[i]} should be above ${finders[i + 1]}',
    );
  }
}

/// Semantics labels in screen-reader traversal order.
List<String> _readingOrder(WidgetTester tester) {
  final List<String> out = <String>[];
  void visit(SemanticsNode node) {
    final SemanticsData data = node.getSemanticsData();
    final String text = <String>[data.label, data.tooltip]
        .where((String s) => s.isNotEmpty)
        .join(' ');
    if (text.isNotEmpty) out.add(text);
    for (final SemanticsNode child
        in node.debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)) {
      visit(child);
    }
  }

  visit(tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
  return out;
}

void _expectReadingOrder(WidgetTester tester, List<String> tokens) {
  final List<String> order = _readingOrder(tester);
  int from = 0;
  for (final String token in tokens) {
    final int i = order.indexWhere((String s) => s == token || s.contains(token), from);
    expect(i, greaterThanOrEqualTo(0), reason: '"$token" not found after #$from in $order');
    from = i + 1;
  }
}

FocusNode _fieldFocus(WidgetTester tester, String label) => tester
    .widget<EditableText>(find.descendant(of: _field(label), matching: find.byType(EditableText)))
    .focusNode;

FocusNode _focusOf(WidgetTester tester, Finder f) => Focus.of(tester.element(f));

Future<void> _tabThrough(WidgetTester tester, List<FocusNode> expected) async {
  for (int i = 0; i < expected.length; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.primaryFocus, same(expected[i]), reason: 'Tab #${i + 1}');
  }
}

void main() {
  group('Hierarchy', () {
    testWidgets('Login: brand, purpose, email, password, Login, recovery, '
        'registration', (tester) async {
      await _pump(tester, '/login');

      _expectTopToBottom(tester, <Finder>[
        find.text('Guardian'),
        find.text('Log in'),
        find.text('Access Guardian with your email and password.'),
        _field('Email'),
        _field('Password'),
        _button('Login'),
        _button('Forgot password?'),
        _button('Create account'),
      ]);
    });

    testWidgets('Register: brand, purpose, fields in their existing order, '
        'Register, Login path', (tester) async {
      await _pump(tester, '/register');

      expect(
        tester.widgetList<TextField>(find.byType(TextField)).map((TextField t) => t.decoration?.labelText),
        <String>['Name', 'Email', 'Password'],
      );
      _expectTopToBottom(tester, <Finder>[
        find.text('Guardian'),
        find.text('Create your account'),
        find.text('Register with your email address.'),
        _field('Name'),
        _field('Email'),
        _field('Password'),
        _button('Register'),
        _button('Back to Login'),
      ]);
    });

    testWidgets('Forgot password: brand, explanation, email, reset action, '
        'path back to Login', (tester) async {
      await _pump(tester, '/forgot-password');

      _expectTopToBottom(tester, <Finder>[
        find.text('Guardian'),
        find.text('Reset your password'),
        find.text('We will send a password reset link to your email address.'),
        _field('Email'),
        _button('Send reset link'),
        _button('Back to Login'),
      ]);
    });

    for (final (String path, String title, _, _) in _screens) {
      testWidgets('$path: the title is a heading and the brand is read once, '
          'as text', (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        await _pump(tester, path);

        expect(tester.getSemantics(find.text(title)), isSemantics(isHeader: true));
        // The shield is decorative; the wordmark carries the name.
        expect(find.bySemanticsLabel('Guardian logo'), findsNothing);
        expect(find.bySemanticsLabel('Guardian'), findsOneWidget);
        handle.dispose();
      });
    }
  });

  group('Screen-reader order', () {
    testWidgets('Login', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _pump(tester, '/login');
      _expectReadingOrder(tester, <String>[
        'Guardian', 'Log in', 'Access Guardian', 'Email', 'Password',
        'Show password', 'Login', 'Forgot password?', 'Create account',
      ]);
      handle.dispose();
    });

    testWidgets('Register', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _pump(tester, '/register');
      _expectReadingOrder(tester, <String>[
        'Back to Login', 'Guardian', 'Create your account', 'Name', 'Email',
        'Password', 'Show password', 'Register', 'Back to Login',
      ]);
      handle.dispose();
    });

    testWidgets('Forgot password', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _pump(tester, '/forgot-password');
      _expectReadingOrder(tester, <String>[
        'Back to Login', 'Guardian', 'Reset your password', 'Email',
        'Send reset link', 'Back to Login',
      ]);
      handle.dispose();
    });
  });

  group('Fields', () {
    testWidgets('every field has a real label, not just a placeholder', (tester) async {
      for (final (String path, _, _, _) in _screens) {
        await _pump(tester, path);
        for (final TextField field in tester.widgetList<TextField>(find.byType(TextField))) {
          expect(field.decoration?.labelText, isNotNull, reason: path);
          expect(find.text(field.decoration!.labelText!), findsOneWidget, reason: path);
        }
      }
    });

    for (final String path in <String>['/login', '/register']) {
      testWidgets('$path: password is obscured and identified as such; the '
          'toggle says what it will do', (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        await _pump(tester, path);

        expect(tester.widget<TextField>(_field('Password')).obscureText, isTrue);
        expect(
          tester.getSemantics(find.descendant(of: _field('Password'), matching: find.byType(EditableText))),
          isSemantics(isObscured: true, isTextField: true),
        );

        await tester.tap(find.byTooltip('Show password'));
        await tester.pump();
        expect(tester.widget<TextField>(_field('Password')).obscureText, isFalse);
        expect(find.byTooltip('Hide password'), findsOneWidget);
        handle.dispose();
      });
    }

    testWidgets('password toggle is at least 48x48 on Android and Windows', (tester) async {
      await _pump(tester, '/login');
      final Finder toggle = find.ancestor(
        of: find.byIcon(Icons.visibility_rounded),
        matching: find.byType(IconButton),
      );

      for (final TargetPlatform platform in <TargetPlatform>[
        TargetPlatform.android,
        TargetPlatform.windows,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        await tester.pumpAndSettle();
        final Size size = tester.getSize(toggle);
        expect(size.width, greaterThanOrEqualTo(48), reason: '$platform');
        expect(size.height, greaterThanOrEqualTo(48), reason: '$platform');
        for (final String link in <String>['Forgot password?', 'Create account']) {
          expect(tester.getSize(_button(link)).height, greaterThanOrEqualTo(48),
              reason: '$link on $platform');
        }
      }
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('Keyboard', () {
    testWidgets('Login: Tab moves email → password → show password → Login → '
        'Forgot password? → Create account', (tester) async {
      await _pump(tester, '/login');

      await _tabThrough(tester, <FocusNode>[
        _fieldFocus(tester, 'Email'),
        _fieldFocus(tester, 'Password'),
        _focusOf(tester, find.byIcon(Icons.visibility_rounded)),
        _focusOf(tester, find.text('Login')),
        _focusOf(tester, find.text('Forgot password?')),
        _focusOf(tester, find.text('Create account')),
      ]);
    });

    testWidgets('Login: keyboard focus on the Login button shows the ring', (tester) async {
      await _pump(tester, '/login');

      bool ringVisible() => (tester
              .widget<CustomPaint>(find.descendant(
                of: find.byType(LoginButton),
                matching: find.byWidgetPredicate(
                    (Widget w) => w is CustomPaint && w.foregroundPainter is FocusRingPainter),
              ))
              .foregroundPainter! as FocusRingPainter)
          .visible;

      expect(ringVisible(), isFalse);
      for (int i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      }
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(_focusOf(tester, find.text('Login'))));
      expect(ringVisible(), isTrue);
    });

    testWidgets('Forgot password: Tab moves back → email → reset → Back to Login, '
        'and Enter on the link returns to Login', (tester) async {
      await _pump(tester, '/forgot-password');

      await _tabThrough(tester, <FocusNode>[
        _focusOf(tester, find.byIcon(Icons.arrow_back_rounded)),
        _fieldFocus(tester, 'Email'),
        _focusOf(tester, find.text('Send reset link')),
        _focusOf(tester, find.text('Back to Login')),
      ]);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Log in'), findsOneWidget);
    });
  });

  group('Back to Login link', () {
    for (final String path in <String>['/register', '/forgot-password']) {
      testWidgets('$path: tapping the link returns to Login', (tester) async {
        await _pump(tester, path);
        await tester.tap(_button('Back to Login'));
        await tester.pumpAndSettle();
        expect(find.text('Log in'), findsOneWidget);
      });
    }
  });

  group('Loading and disabled', () {
    testWidgets('no progress indicator at rest on any screen', (tester) async {
      for (final (String path, _, _, _) in _screens) {
        await _pump(tester, path);
        expect(find.byType(CircularProgressIndicator), findsNothing, reason: path);
        expect(find.byType(LinearProgressIndicator), findsNothing, reason: path);
      }
    });

    testWidgets('Login in flight: label stays, spinner shows, every action is '
        'inactive', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _pump(tester, '/login');
      await tester.enterText(_field('Email'), 'riya@example.com');
      await tester.enterText(_field('Password'), 'secret123');
      await tester.tap(_button('Login'));
      await tester.pump();

      expect(find.descendant(of: find.byType(LoginButton), matching: find.byType(CircularProgressIndicator)),
          findsOneWidget);
      expect(find.text('Login'), findsOneWidget);
      expect(tester.getSemantics(_button('Login')),
          isSemantics(label: 'Login', isButton: true, hasEnabledState: true, isEnabled: false));
      for (final String label in <String>['Login', 'Forgot password?', 'Create account']) {
        expect(tester.widget<ButtonStyleButton>(_button(label)).onPressed, isNull, reason: label);
      }
      handle.dispose();
    });

    testWidgets('Register in flight: both ways back to Login are inactive', (tester) async {
      await _pump(tester, '/register');
      await tester.enterText(_field('Name'), 'Riya');
      await tester.enterText(_field('Email'), 'riya@example.com');
      await tester.enterText(_field('Password'), 'secret123');
      await tester.tap(_button('Register'));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(_button('Register')).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(_button('Back to Login')).onPressed, isNull);
      expect(
        tester.widget<IconButton>(find.ancestor(
          of: find.byIcon(Icons.arrow_back_rounded),
          matching: find.byType(IconButton),
        )).onPressed,
        isNull,
      );
    });

    testWidgets('Forgot password in flight: reset and Back to Login are inactive',
        (tester) async {
      await _pump(tester, '/forgot-password');
      await tester.enterText(_field('Email'), 'riya@example.com');
      await tester.tap(_button('Send reset link'));
      await tester.pump();

      expect(find.text('Send reset link'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(_button('Send reset link')).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(_button('Back to Login')).onPressed, isNull);
    });
  });

  group('Errors (existing AuthFailure messages, existing snack bar)', () {
    testWidgets('Login: the failure message is shown as text and input is kept',
        (tester) async {
      await _pump(tester, '/login', failing: true);
      await tester.enterText(_field('Email'), 'riya@example.com');
      await tester.enterText(_field('Password'), 'wrong');
      await tester.tap(_button('Login'));
      await tester.pumpAndSettle();

      expect(find.descendant(of: find.byType(SnackBar), matching: find.text('Incorrect password. Try again.')),
          findsOneWidget);
      expect(find.text('riya@example.com'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('Register: the failure message is shown as text', (tester) async {
      await _pump(tester, '/register', failing: true);
      await tester.tap(_button('Register'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byType(SnackBar),
          matching: find.text('An account already exists for that email.')), findsOneWidget);
    });

    testWidgets('Forgot password: a failure shows the failure, never the sent '
        'message', (tester) async {
      await _pump(tester, '/forgot-password', failing: true);
      await tester.tap(_button('Send reset link'));
      await tester.pumpAndSettle();
      expect(find.text('No account found for that email.'), findsOneWidget);
      expect(find.text('Password reset email sent.'), findsNothing);
    });
  });

  group('Honesty', () {
    testWidgets('no invented status, marketing or features on any screen', (tester) async {
      for (final (String path, _, _, _) in _screens) {
        await _pump(tester, path);
        for (final String fake in <String>[
          'Welcome', 'Secure access', 'Online', 'Offline', 'Verified',
          'Signed in', 'Success', 'Encrypted', 'Security', 'secure',
          'Remember me', 'Google', 'Apple', 'Face ID', 'Fingerprint',
          'Terms', 'team', '%',
        ]) {
          expect(find.textContaining(fake), findsNothing, reason: '"$fake" on $path');
        }
      }
    });
  });

  group('Layout', () {
    for (final (String path, _, String last, String action) in _screens) {
      for (final (double w, double h) in <(double, double)>[(320, 640), (390, 844)]) {
        for (final double scale in <double>[1.6, 2.0]) {
          testWidgets('$path at ${w.toInt()}px, ${scale}x: no overflow, labels '
              'visible, actions reachable', (tester) async {
            await _pump(tester, path, width: w, height: h, textScale: scale);
            expect(tester.takeException(), isNull);

            for (final TextField field in tester.widgetList<TextField>(find.byType(TextField))) {
              expect(find.text(field.decoration!.labelText!), findsOneWidget);
            }
            final Rect primary = tester.getRect(_button(action));
            expect(primary.height, greaterThanOrEqualTo(48));
            expect(primary.left, greaterThanOrEqualTo(0));
            expect(primary.right, lessThanOrEqualTo(w));

            await tester.ensureVisible(_button(last));
            await tester.pumpAndSettle();
            expect(find.text(last).hitTestable(), findsOneWidget);
          });
        }
      }
    }

    for (final double w in <double>[480, 1280, 1920]) {
      testWidgets('Windows ${w.toInt()}px: one restrained, centred column', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        for (final (String path, _, _, String action) in _screens) {
          await _pump(tester, path, width: w, height: 900);
          expect(tester.takeException(), isNull);

          final Rect field = tester.getRect(_field('Email'));
          expect(field.width, lessThanOrEqualTo(AuthPage.maxContentWidth), reason: path);
          expect(field.center.dx, closeTo(w / 2, 1), reason: path);
          expect(tester.getRect(_button(action)).width, field.width, reason: path);
        }
        debugDefaultTargetPlatformOverride = null;
      });
    }
  });
}
