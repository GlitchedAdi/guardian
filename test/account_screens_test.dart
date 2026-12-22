// Edit name, Privacy and the administrators' account list.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guardian/features/admin/presentation/admin_dashboard.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/auth/services/firestore_user_service.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/settings/presentation/edit_name_dialog.dart';
import 'package:guardian/features/settings/presentation/privacy_screen.dart';

import 'support/family_app.dart';

class _Users implements FirestoreUserService {
  final List<(String, String)> renamed = <(String, String)>[];
  List<AppUser> all = <AppUser>[];
  bool fail = false;
  bool hang = false;

  @override
  Future<void> updateName({required String uid, required String name}) async {
    if (fail) throw StateError('offline');
    renamed.add((uid, name));
    if (hang) await Completer<void>().future;
  }

  @override
  Future<List<AppUser>> listUsers({required int limit}) async {
    if (fail) throw StateError('offline');
    return all.take(limit).toList();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Connections extends FakeRelationships {
  _Connections() : super(<String, GuardianRelationship>{});

  final List<(String, String)> shown = <(String, String)>[];
  String? failFor;

  @override
  Future<void> updateGuardianIdentity(String id, {required String displayName, required String email}) async {
    if (id == failFor) throw StateError('offline');
    shown.add((id, displayName));
  }

  @override
  Future<void> updateProtectedPersonIdentity(String id, {required String displayName}) async {
    if (id == failFor) throw StateError('offline');
    shown.add((id, displayName));
  }
}

AppUser _user(int i, {String? name, AuthRole role = AuthRole.user}) => AppUser(
      uid: 'u$i',
      name: name ?? 'Person $i',
      email: 'person$i@example.com',
      role: role,
      createdAt: DateTime(2026, 1, 1).add(Duration(hours: i)),
      isOnline: false,
    );

void main() {
  late _Users users;
  late _Connections connections;
  setUp(() {
    users = _Users();
    connections = _Connections();
  });

  List<Override> overrides() => <Override>[
        firestoreUserServiceProvider.overrideWithValue(users),
      ];

  Future<FamilyApp> open(
    WidgetTester tester, {
    Widget? screen,
    bool asGuardian = true,
    double textScale = 1,
    Size size = const Size(390, 844),
  }) async {
    final FamilyApp app = FamilyApp(
      asGuardian: asGuardian,
      textScale: textScale,
      connections: <GuardianRelationship>[connection('r1'), if (asGuardian) connection('r2')],
      relationshipRepository: connections,
      extra: overrides(),
    );
    await app.pump(tester, size: size);
    final BuildContext context = tester.element(find.byType(Scaffold).first);
    if (screen != null) {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    } else {
      showEditNameDialog(context, _user(1, name: 'Arjun'));
    }
    await tester.pumpAndSettle();
    return app;
  }

  Future<void> save(WidgetTester tester, String name) async {
    await tester.enterText(find.widgetWithText(TextField, 'Name'), name);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  }

  group('Edit name', () {
    testWidgets('a guardian\'s new name is saved and shown on every connection', (tester) async {
      await open(tester);
      await save(tester, '  Arjun Rao ');
      expect(users.renamed, <(String, String)>[('u1', 'Arjun Rao')]);
      expect(connections.shown, <(String, String)>[('r1', 'Arjun Rao'), ('r2', 'Arjun Rao')]);
      expect(find.byType(EditNameDialog), findsNothing);
    });

    testWidgets('a protected person\'s new name reaches their guardian', (tester) async {
      await open(tester, asGuardian: false);
      await save(tester, 'Meera Rao');
      expect(connections.shown, <(String, String)>[('r1', 'Meera Rao')]);
    });

    testWidgets('an empty name isn\'t saved; the same name is saved again, to repair a partial change', (tester) async {
      await open(tester);
      await save(tester, '   ');
      expect(find.text('Enter your name.'), findsOneWidget);
      expect(users.renamed, isEmpty);
      await save(tester, 'Arjun');
      expect(find.byType(EditNameDialog), findsNothing);
      expect(connections.shown, hasLength(2));
    });

    testWidgets('a failure keeps what was typed; a partial one says so', (tester) async {
      await open(tester);
      users.fail = true;
      await save(tester, 'New');
      expect(find.textContaining('Couldn\'t save your name'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'New'), findsOneWidget);
      expect(connections.shown, isEmpty);

      users.fail = false;
      connections.failFor = 'r2';
      await save(tester, 'New');
      expect(find.textContaining('not everyone'), findsOneWidget);
    });
  });

  testWidgets('offline: a new name isn\'t called lost, and goes to the connections too', (tester) async {
    await open(tester);
    users.hang = true;
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'New');
    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(seconds: 21));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Not confirmed yet'), findsOneWidget);
    expect(connections.shown, <(String, String)>[('r1', 'New'), ('r2', 'New')]);
  });

  group('Accounts', () {
    testWidgets('newest first; search matches names and emails', (tester) async {
      users.all = <AppUser>[_user(1, name: 'Ada', role: AuthRole.admin), _user(2, name: ''), _user(3, name: 'Meera')];
      await open(tester, screen: const AdminDashboard());
      expect(find.text('3 accounts'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Meera')).dy, lessThan(tester.getTopLeft(find.text('Ada')).dy));
      expect(find.text('Administrator'), findsOneWidget);
      expect(find.text('No name'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'MEE');
      await tester.pumpAndSettle();
      expect(find.text('1 of 3 accounts'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'person2@');
      await tester.pumpAndSettle();
      expect(find.text('No name'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('No match in 3 accounts'), findsOneWidget);
    });

    testWidgets('a full page is never presented as everyone', (tester) async {
      users.all = <AppUser>[for (int i = 0; i < 350; i++) _user(i)];
      await open(tester, screen: const AdminDashboard());
      expect(find.text('Showing the first $adminUserLimit accounts'), findsOneWidget);
      await tester.fling(find.byType(CustomScrollView), const Offset(0, -9000), 9000);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failure can be retried', (tester) async {
      users
        ..fail = true
        ..all = <AppUser>[_user(1)];
      await open(tester, screen: const AdminDashboard());
      expect(find.text('Couldn\'t load accounts'), findsOneWidget);
      users.fail = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('1 account'), findsOneWidget);
    });
  });

  for (final (Size size, double scale) in <(Size, double)>[
    (const Size(320, 568), 2),
    (const Size(844, 390), 1),
  ]) {
    testWidgets('nothing overflows at ${size.width.toInt()}x${size.height.toInt()}, ${scale}x', (tester) async {
      users.all = <AppUser>[
        _user(1, name: 'Anantharaman Venkatasubramanian-Krishnamoorthy', role: AuthRole.admin),
      ];
      for (final Widget? screen in <Widget?>[const AdminDashboard(), const PrivacyScreen(), null]) {
        await open(tester, screen: screen, textScale: scale, size: size);
        expect(tester.takeException(), isNull, reason: '$screen');
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
