// QR invitations: the payload, scanning (camera faked), and the entry point.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/widgets.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/presentation/add_family.dart';
import 'package:guardian/features/family/presentation/create_invitation_screen.dart';
import 'package:guardian/features/family/presentation/invitation_redeem.dart';
import 'package:guardian/features/family/presentation/invitation_review_screen.dart';
import 'package:guardian/features/family/presentation/join_invitation_screen.dart';
import 'package:guardian/features/family/presentation/scan_invitation_screen.dart';
import 'package:guardian/features/family/providers/family_providers.dart';
import 'package:guardian/features/family/repositories/relationship_repository.dart';
import 'package:guardian/features/family/services/code_scanner.dart';
import 'package:guardian/features/family/services/invitation_qr.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'support/location_fakes.dart';

const String _code = 'K7Q2M9XW4DPV8RTZ3HNB';
const String _payload = 'guardian-invite:v1:$_code';

class _Session implements CodeScannerSession {
  final StreamController<String> _codes = StreamController<String>.broadcast();
  final List<String> calls = <String>[];

  @override
  final ValueNotifier<CodeScannerStatus> status =
      ValueNotifier<CodeScannerStatus>(CodeScannerStatus.ready);
  @override
  final ValueNotifier<bool?> torchOn = ValueNotifier<bool?>(false);

  void see(String text) => _codes.add(text);

  @override
  Stream<String> get codes => _codes.stream;
  @override
  Widget buildPreview() => const ColoredBox(color: Colors.black, key: ValueKey<String>('preview'));
  @override
  Future<void> start() async => calls.add('start');
  @override
  Future<void> stop() async => calls.add('stop');
  @override
  Future<void> freeze() async => calls.add('freeze');
  @override
  Future<void> toggleTorch() async => torchOn.value = !torchOn.value!;
  @override
  void dispose() => calls.add('dispose');
}

class _Scanner implements CodeScanner {
  _Scanner({this.isSupported = true});

  @override
  final bool isSupported;
  final _Session session = _Session();

  @override
  CodeScannerSession open() => session;
}

class _Repo implements RelationshipRepository {
  final Map<String, GuardianRelationship> rels = <String, GuardianRelationship>{};
  final List<String> calls = <String>[];
  final StreamController<void> _changes = StreamController<void>.broadcast();
  Object result = 'rel-1';

  /// Acceptance waits for the server while this is set.
  Completer<void>? server;

  void put(GuardianRelationship r) {
    rels[r.id] = r;
    _changes.add(null);
  }

  @override
  Future<CreatedInvitation> createInvitation({
    required String guardianUid,
    required RelationshipRole role,
    String? guardianDisplayName,
    String? guardianEmail,
  }) async =>
      const CreatedInvitation(relationshipId: 'rel-new', code: _code);

  @override
  Future<String> redeemInvitation({required String code, required String uid}) async {
    calls.add('redeem:$code:$uid');
    if (result is Exception) throw result;
    return result as String;
  }

  @override
  Future<bool> acceptInvitation(String id, {String? displayName}) async {
    calls.add('accept:$id');
    // As Firestore: shown on this device before the server has it.
    put(rels[id]!.copyWith(status: RelationshipStatus.accepted));
    if (server != null) await server!.future;
    return true;
  }

  @override
  Stream<GuardianRelationship?> watchRelationship(String id) async* {
    yield rels[id];
    yield* _changes.stream.map((_) => rels[id]);
  }

  @override
  Future<UserExperience> resolveExperience(String uid) async => UserExperience.protectedPerson;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

GuardianRelationship _rel({
  String id = 'rel-1',
  String protectedPersonUid = 'bob',
  RelationshipStatus status = RelationshipStatus.pending,
  String? protectedName,
}) =>
    GuardianRelationship(
      id: id,
      guardianUid: 'alice',
      protectedPersonUid: protectedPersonUid,
      status: status,
      role: RelationshipRole.sibling,
      initiatedBy: 'alice',
      createdAt: DateTime(2026, 10, 7),
      updatedAt: DateTime(2026, 10, 7),
      guardianDisplayName: 'Alice Sharma',
      guardianEmail: 'alice@example.com',
      protectedPersonDisplayName: protectedName,
    );

class _App {
  final _Repo repo = _Repo()..put(_rel());
  _Scanner scanner = _Scanner();
  final FakeDeviceLocationSource device = FakeDeviceLocationSource();

  Future<void> pump(
    WidgetTester tester,
    String at, {
    Size size = const Size(390, 844),
    double textScale = 1,
    bool reduceMotion = false,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final GoRouter router = GoRouter(
      initialLocation: at,
      routes: <RouteBase>[
        GoRoute(
          path: '/home',
          name: 'user',
          builder: (_, _) => const Scaffold(
            body: Column(children: <Widget>[AddFamilyButton(), AddFamilyButton.icon(label: 'Add someone')]),
          ),
        ),
        GoRoute(
          path: '/conversation/:id',
          name: 'conversation',
          builder: (_, GoRouterState s) => Text('Conversation ${s.pathParameters['id']}'),
        ),
        GoRoute(path: '/protected', name: 'protected', builder: (_, _) => const Text('Protected home')),
        GoRoute(path: '/invite', name: 'family-invite', builder: (_, _) => const CreateInvitationScreen()),
        GoRoute(path: '/join', name: 'family-join', builder: (_, _) => const JoinInvitationScreen()),
        GoRoute(path: '/scan', name: 'family-scan', builder: (_, _) => const ScanInvitationScreen()),
        GoRoute(
          path: '/review/:id',
          name: 'family-invitation',
          builder: (_, GoRouterState s) => InvitationReviewScreen(relationshipId: s.pathParameters['id']!),
        ),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...locationOverrides(source: device),
        codeScannerProvider.overrideWithValue(scanner),
        relationshipRepositoryProvider.overrideWithValue(repo),
        currentAppUserProvider.overrideWith((ref) async => AppUser(
              uid: 'bob',
              name: 'Bob Kumar',
              email: 'bob@example.com',
              role: AuthRole.user,
              createdAt: DateTime(2026),
              isOnline: true,
            )),
      ],
      child: MaterialApp.router(
        theme: AppTheme.dark(),
        routerConfig: router,
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: reduceMotion,
          ),
          child: child!,
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  group('Payload', () {
    test('is a private format that reads back to the code, not a web address', () {
      expect(InvitationQr.encode('k7q2-m9xw-4dpv-8rtz-3hnb'), _payload);
      expect(InvitationQr.decode(_payload), _code);
      expect(InvitationQr.decode('  $_payload\n'), _code);
      expect(Uri.parse(_payload).scheme, isNot(startsWith('http')));
      expect(() => InvitationQr.encode('nope'), throwsArgumentError);
    });

    test('anything else is foreign', () {
      for (final String other in <String>[
        '', 'https://example.com/$_code', 'WIFI:S:home;T:WPA;P:secret;;', _code,
        'guardian-invite:v2:$_code', 'guardian-invite:v1:', 'guardian-invite:v1:short',
        '$_payload-extra', 'https://example.com/?q=$_payload',
      ]) {
        expect(InvitationQr.decode(other), isNull, reason: other);
      }
    });
  });

  group('Showing the code', () {
    testWidgets('a large QR of exactly this code, with the typed one below', (tester) async {
      await _App().pump(tester, '/invite');
      await _tap(tester, find.text('Sibling'));
      final Finder qr = find.byType(QrImageView);
      expect(tester.getSize(qr).width, greaterThan(300));
      expect(tester.widget<QrImageView>(qr).backgroundColor, Colors.white);
      expect(tester.widget<QrImageView>(qr).padding.left / tester.getSize(qr).width,
          closeTo(4 / 37, 0.001), reason: 'four modules of quiet zone');
      expect(tester.getTopLeft(find.byType(SelectableText)).dy, greaterThan(tester.getBottomLeft(qr).dy));
      expect(find.bySemanticsLabel(RegExp('QR code')), findsOneWidget);
    });

    testWidgets('gives way to "waiting", then "connected", as they answer', (tester) async {
      final _App app = _App();
      await app.pump(tester, '/invite');
      await _tap(tester, find.text('Sibling'));
      app.repo.put(_rel(id: 'rel-new', protectedPersonUid: 'meera'));
      await tester.pumpAndSettle();
      expect(find.text('They have your code'), findsOneWidget);
      expect(find.byType(QrImageView), findsNothing, reason: 'it works only once');
      app.repo.put(_rel(
        id: 'rel-new', protectedPersonUid: 'meera',
        status: RelationshipStatus.accepted, protectedName: 'Meera',
      ));
      await tester.pumpAndSettle();
      expect(find.text('You\'re connected'), findsOneWidget);
      expect(find.textContaining('Meera accepted.'), findsOneWidget);
      await _tap(tester, find.text('Message Meera'));
      expect(find.text('Conversation rel-new'), findsOneWidget);
    });
  });

  group('Scanning', () {
    testWidgets('leads to the review, never past it, and is felt', (tester) async {
      final List<Object?> haptics = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments);
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      final _App app = _App();
      await app.pump(tester, '/scan');
      app.scanner.session.see(_payload);
      await tester.pumpAndSettle();

      expect(find.byType(InvitationReviewScreen), findsOneWidget);
      expect(find.text('Alice Sharma'), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);
      expect(app.repo.calls, <String>['redeem:$_code:bob'], reason: 'nothing is accepted by scanning');
      expect(haptics, hasLength(1));
      expect(app.scanner.session.calls, <String>['freeze', 'dispose']);
    });

    testWidgets('one code is used once, however often the camera reports it', (tester) async {
      final _App app = _App()..repo.result = const InvitationUnavailable();
      await app.pump(tester, '/scan');
      app.scanner.session..see(_payload)..see(_payload);
      await tester.pump();
      app.scanner.session.see(_payload);
      await tester.pumpAndSettle();
      expect(find.text(InvitationMessages.unavailable), findsOneWidget);
      app.scanner.session.see(_payload);
      await tester.pumpAndSettle();
      expect(app.repo.calls, hasLength(1));

      app.repo.result = 'rel-1';
      await _tap(tester, find.text('Scan again'));
      expect(app.scanner.session.calls, <String>['freeze', 'start']);
      app.scanner.session.see(_payload);
      await tester.pumpAndSettle();
      expect(find.byType(InvitationReviewScreen), findsOneWidget);
    });

    testWidgets('a foreign code is ignored calmly and its content never shown', (tester) async {
      final _App app = _App();
      await app.pump(tester, '/scan');
      app.scanner.session.see('https://evil.example/x');
      await tester.pumpAndSettle();
      expect(find.text(ScanInvitationScreen.foreignCodeMessage), findsOneWidget);
      expect(find.textContaining('evil'), findsNothing);
      expect(app.repo.calls, isEmpty);
      app.scanner.session.see(_payload);
      await tester.pumpAndSettle();
      expect(find.byType(InvitationReviewScreen), findsOneWidget);
    });

    testWidgets('someone they already know: the way to that invitation', (tester) async {
      final _App app = _App()
        ..repo.result = const AlreadyConnected(
          relationshipId: 'rel-1', status: RelationshipStatus.pending, guardianDisplayName: 'Alice Sharma');
      await app.pump(tester, '/scan');
      app.scanner.session.see(_payload);
      await tester.pumpAndSettle();
      expect(find.text(InvitationMessages.pending('Alice Sharma')), findsOneWidget);
      await _tap(tester, find.text('Review invitation'));
      expect(find.byType(InvitationReviewScreen), findsOneWidget);
    });

    testWidgets('without permission: settings, and it starts again only after going there', (tester) async {
      final _App app = _App();
      app.scanner.session.status.value = CodeScannerStatus.denied;
      await app.pump(tester, '/scan');
      void resume() {
        for (final AppLifecycleState s in <AppLifecycleState>[
          AppLifecycleState.inactive, AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(s);
        }
      }

      resume();
      expect(app.scanner.session.calls, isNot(contains('start')), reason: 'would ask twice');
      await _tap(tester, find.text('Open settings'));
      expect(app.device.appSettingsOpened, 1);
      resume();
      expect(app.scanner.session.calls.last, 'start');
      app.scanner.session.status.value = CodeScannerStatus.ready;
      await tester.pumpAndSettle();
      expect(find.text('Scan their code'), findsOneWidget);
      await _tap(tester, find.text('Type the code'));
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('the torch is named by what it will do, and absent without one', (tester) async {
      final _App app = _App();
      await app.pump(tester, '/scan');
      await _tap(tester, find.byTooltip('Turn torch on'));
      expect(find.byTooltip('Turn torch off'), findsOneWidget);
      app.scanner.session.torchOn.value = null;
      await tester.pumpAndSettle();
      expect(find.byTooltip('Turn torch off'), findsNothing);
    });

    testWidgets('turning the phone keeps the camera running', (tester) async {
      final _App app = _App();
      await app.pump(tester, '/scan');
      final Element before = tester.element(find.byKey(const ValueKey<String>('preview')));
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      expect(tester.element(find.byKey(const ValueKey<String>('preview'))), same(before));
    });

    testWidgets('where scanning isn\'t possible there is only typing', (tester) async {
      await (_App()..scanner = _Scanner(isSupported: false)).pump(tester, '/scan');
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text('Scan the code instead'), findsNothing);
    });

    testWidgets('real scanner: phones only', (tester) async {
      for (final (TargetPlatform p, bool can) in <(TargetPlatform, bool)>[
        (TargetPlatform.android, true), (TargetPlatform.iOS, true),
        (TargetPlatform.windows, false), (TargetPlatform.linux, false),
      ]) {
        debugDefaultTargetPlatformOverride = p;
        expect(const MobileCodeScanner().isSupported, can, reason: p.name);
      }
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('Accepting', () {
    testWidgets('is said, and leaves, only once the server has it', (tester) async {
      final _App app = _App()..repo.server = Completer<void>();
      await app.pump(tester, '/review/rel-1');
      await tester.ensureVisible(find.text('Accept'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accept'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('You\'re connected'), findsNothing);
      app.repo.server!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('You\'re connected'), findsOneWidget);
      final Finder ring = find.byWidgetPredicate((Widget w) =>
          w is CustomPaint && w.foregroundPainter is SuccessRingPainter &&
          (w.foregroundPainter! as SuccessRingPainter).progress.isAnimating);
      expect(ring, findsOneWidget, reason: 'one pulse, on the person');
      await tester.pumpAndSettle();
      expect(find.text('Protected home'), findsOneWidget);
    });
  });

  testWidgets('small phone, large text: the QR code is whole and the camera gets half',
      (tester) async {
    const Size small = Size(320, 568);
    final _App app = _App();
    await app.pump(tester, '/invite', size: small, textScale: 2);
    await _tap(tester, find.text('Sibling'));
    expect(tester.getRect(find.byType(QrImageView)).bottom, lessThan(small.height));
    await app.pump(tester, '/scan', size: small, textScale: 2);
    expect(tester.getSize(find.byKey(const ValueKey<String>('preview'))).height,
        greaterThanOrEqualTo(small.height / 2));
  });

  group('Add family', () {
    testWidgets('both ways round, from either form of the button', (tester) async {
      final _App app = _App();
      await app.pump(tester, '/home');
      await _tap(tester, find.text('Add family'));
      await _tap(tester, find.text('Show my code'));
      expect(find.byType(CreateInvitationScreen), findsOneWidget);
      await _tap(tester, find.byType(BackButton));
      await _tap(tester, find.byTooltip('Add someone'));
      await _tap(tester, find.text('Scan a code'));
      expect(find.byType(ScanInvitationScreen), findsOneWidget);
    });

    testWidgets('stays clear of the phone\'s navigation buttons', (tester) async {
      tester.view.viewPadding = const FakeViewPadding(bottom: 48);
      tester.view.padding = const FakeViewPadding(bottom: 48);
      addTearDown(tester.view.reset);
      await _App().pump(tester, '/home');
      await _tap(tester, find.text('Add family'));
      final double screen = tester.view.physicalSize.height / tester.view.devicePixelRatio;
      final double buttons = 48 / tester.view.devicePixelRatio;
      expect(tester.getBottomLeft(find.text('They\'ll look out for you.')).dy, lessThan(screen - buttons));
    });
  });

  for (final (Size size, double scale) in <(Size, double)>[
    (const Size(320, 568), 1), (const Size(320, 568), 2), (const Size(844, 390), 1),
    (const Size(568, 320), 2), (const Size(1280, 800), 1),
  ]) {
    testWidgets('lays out at ${size.width.toInt()}x${size.height.toInt()} ${scale}x', (tester) async {
      final _App app = _App()..repo.result = const InvitationUnavailable();
      await app.pump(tester, '/home', size: size, textScale: scale, reduceMotion: true);
      await _tap(tester, find.text('Add family'));
      expect(tester.takeException(), isNull);
      await app.pump(tester, '/invite', size: size, textScale: scale, reduceMotion: true);
      await _tap(tester, find.text('Sibling'));
      expect(tester.takeException(), isNull);
      await app.pump(tester, '/scan', size: size, textScale: scale, reduceMotion: true);
      expect(tester.takeException(), isNull);
      app.scanner.session.see(_payload);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Type the code'));
      await tester.pumpAndSettle();
      expect(find.text('Type the code').hitTestable(), findsOneWidget);
    });
  }
}
