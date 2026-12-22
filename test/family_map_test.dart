// The family map: a pin only for a real shared location, always with its age;
// tiles asked for only when the map is seen; every state in words; no
// coordinates on screen; no network in tests.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/person_avatar.dart';
import 'package:guardian/features/dashboard/presentation/pages/location_page.dart';
import 'package:guardian/features/dashboard/presentation/widgets/page_active.dart';
import 'package:guardian/features/dashboard/presentation/widgets/dashboard_page_frame.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/providers/family_providers.dart';
import 'package:guardian/features/location/models/location_models.dart';
import 'package:guardian/features/location/presentation/family_map.dart';
import 'package:guardian/features/location/presentation/family_map_screen.dart';
import 'package:guardian/features/location/presentation/location_text.dart';
import 'package:guardian/features/location/presentation/open_in_maps_button.dart';
import 'package:guardian/features/location/presentation/person_map_preview.dart';

import 'support/location_fakes.dart';
import 'support/map_fakes.dart';

GuardianRelationship _rel(String id, String name) => GuardianRelationship(
      id: id, guardianUid: 'me', protectedPersonUid: 'p_$id',
      status: RelationshipStatus.accepted, role: RelationshipRole.child, initiatedBy: 'me',
      createdAt: DateTime(2026, 3, 1), updatedAt: DateTime(2026, 3, 1),
      protectedPersonDisplayName: name,
    );

SharedLocation _at(double lat, double lng, Duration ago, {double? accuracy = 15}) => SharedLocation(
      latitude: lat, longitude: lng, accuracyMeters: accuracy,
      recordedAt: DateTime.now().subtract(ago),
    );

ProtectedPersonLocationShare _share(SharedLocation? at) => ProtectedPersonLocationShare(latest: at);

final SharedLocation _here = _at(12.9716, 77.5946, const Duration(minutes: 5));
final SharedLocation _there = _at(12.9900, 77.6200, const Duration(hours: 2));

void main() {
  late FakeTiles tiles;
  late FakeLocationRepository repo;
  late List<Uri> opened;
  setUp(() {
    tiles = FakeTiles();
    repo = FakeLocationRepository();
    opened = <Uri>[];
  });

  Future<void> show(
    WidgetTester tester,
    Widget home, {
    List<GuardianRelationship> people = const <GuardianRelationship>[],
    Size size = const Size(390, 844),
    double textScale = 1,
    bool still = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        ...locationOverrides(repository: repo),
        guardianRelationshipsProvider.overrideWith((ref) => Stream.value(people)),
        linkOpenerProvider.overrideWithValue((Uri uri) async {
          opened.add(uri);
          return true;
        }),
        tiles.override,
      ],
      child: MaterialApp(
        theme: AppTheme.dark(),
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: still,
          ),
          child: child!,
        ),
        home: home,
      ),
    ));
    await tester.pumpAndSettle();
  }

  MapCamera camera(WidgetTester tester) =>
      tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController!.camera;

  group('One person', () {
    testWidgets('preview: pin and credit, no label over the streets; opens the full map', (tester) async {
      repo.shares['r1'] = _share(_here);
      await show(tester, const Scaffold(body: PersonMapPreview(relationshipId: 'r1', name: 'Meera')),
          people: <GuardianRelationship>[_rel('r1', 'Meera')]);

      expect(find.text('M'), findsOneWidget);
      expect(find.textContaining('5 minutes ago'), findsNothing, reason: 'said next to the map');
      expect(find.text(mapAttribution), findsOneWidget);
      expect(find.textContaining('°'), findsNothing);
      expect(tiles.headers.single['User-Agent'], contains('io.github.empi69.guardian'));

      await tester.tap(find.byType(PersonMapPreview));
      await tester.pumpAndSettle();
      expect(find.byType(FamilyMapScreen), findsOneWidget);
      expect(find.text('Last location 5 minutes ago.'), findsOneWidget);
      expect(find.text('They could be up to 15 metres from the pin.'), findsOneWidget);

      await tester.tap(find.byTooltip('Close map'));
      await tester.pumpAndSettle();
      expect(find.byType(FamilyMapScreen), findsNothing);
    });

    testWidgets('off, waiting and failed are words, never a map', (tester) async {
      repo.shares['r2'] = _share(null);
      await show(
        tester,
        const Scaffold(
          body: Column(children: <Widget>[
            PersonMapPreview(relationshipId: 'r1', name: 'Meera'),
            PersonMapPreview(relationshipId: 'r2', name: 'Kabir'),
            GuardianMapPreview(relationshipId: 'r1', name: 'Arjun'),
            GuardianMapPreview(relationshipId: 'r1', name: 'Hidden', hideWhenNotShared: true),
          ]),
        ),
      );
      expect(find.text(PersonMapPreview.offMessage('Meera')), findsOneWidget);
      expect(find.text(PersonMapPreview.waitingMessage('Kabir')), findsOneWidget);
      expect(find.text(GuardianMapPreview.notSharedMessage('Arjun')), findsOneWidget);
      expect(find.textContaining('Hidden'), findsNothing);
      expect(find.byType(FlutterMap), findsNothing);
      expect(tiles.requested, isEmpty);
    });

    testWidgets("a guardian's shared location: preview and full map", (tester) async {
      repo.guardianLocations['r1'] = _here;
      await show(tester, const Scaffold(body: GuardianMapPreview(relationshipId: 'r1', name: 'Arjun')));
      expect(find.text('A'), findsOneWidget);
      await tester.tap(find.byType(GuardianMapPreview));
      await tester.pumpAndSettle();
      expect(find.text(LocationText.fromGuardian), findsOneWidget);
      expect(find.textContaining('ago'), findsNothing);
      expect(find.textContaining('metres'), findsNothing);
    });

    testWidgets("a guardian's old location looks and reads exactly like a new one", (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final DateTime now = DateTime.now();
      Color? circle() => tester
          .widget<CircleLayer<Object>>(find.byWidgetPredicate((Widget w) => w is CircleLayer<Object>))
          .circles
          .single
          .borderColor;
      final Set<Color?> colours = <Color?>{};
      for (final SharedLocation place in <SharedLocation>[_here, _there]) {
        final MapPerson arjun = MapPerson(id: 'r1', name: 'Arjun', place: place, fromGuardian: true);
        expect(arjun.isOld(now), isFalse);
        await show(tester, Scaffold(body: SizedBox(height: 300, child: FamilyMap.preview(people: <MapPerson>[
          arjun,
          MapPerson(id: 'me', name: 'You', place: _at(12.95, 77.5, const Duration(minutes: 5))),
        ]))));
        expect(find.bySemanticsLabel(RegExp('^Map. Arjun: Last shared location. They may be somewhere else now. You:')),
            findsOneWidget);
        expect(find.textContaining('Last shared location', findRichText: true), findsOneWidget);
        expect(find.textContaining('utdated', findRichText: true), findsNothing);
        expect(find.descendant(of: find.byType(FamilyMap), matching: find.byWidgetPredicate((Widget w) =>
            w is ColorFiltered && w.child is MediaQuery)), findsNothing, reason: 'no grey pin');
        await show(tester, Scaffold(body: SizedBox(height: 300, child: FamilyMap.preview(people: <MapPerson>[arjun]))));
        colours.add(circle());
      }
      expect(colours, hasLength(1));
      handle.dispose();
    });

    testWidgets('paused: the last pin stays, with when, on the map and the full map', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final DateTime at = DateTime.now().subtract(const Duration(minutes: 1));
      repo.shares['r1'] = FakeLocationRepository.pausedShare(_share(_here), at: at);
      await show(tester, const Scaffold(body: PersonMapPreview(relationshipId: 'r1', name: 'Meera')),
          people: <GuardianRelationship>[_rel('r1', 'Meera')]);
      final String line = LocationText.lastLocation(repo.shares['r1']!.latest!, DateTime.now());
      expect(line, startsWith('Paused at '));
      expect(find.bySemanticsLabel('Map. Meera: $line'), findsOneWidget);
      await tester.tap(find.byType(PersonMapPreview));
      await tester.pumpAndSettle();
      expect(find.text(line), findsOneWidget);
      handle.dispose();
    });

    testWidgets('an outdated location says so', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      repo.shares['r1'] = _share(_there);
      await show(tester, const Scaffold(body: PersonMapPreview(relationshipId: 'r1', name: 'Dev')));
      expect(find.bySemanticsLabel('Map. Dev: Outdated: last location 2 hours ago.'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('screen reader and keyboard: one button with the state in words', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      repo.shares['r1'] = _share(_here);
      await show(tester, const Scaffold(body: PersonMapPreview(relationshipId: 'r1', name: 'Meera')),
          people: <GuardianRelationship>[_rel('r1', 'Meera')]);
      expect(find.bySemanticsLabel('Map. Meera: Last location 5 minutes ago.'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(FamilyMapScreen), findsOneWidget);
      handle.dispose();
    });
  });

  group('Tiles', () {
    testWidgets('none are asked for until the page is really looked at', (tester) async {
      repo.shares['r1'] = _share(_here);
      final ValueNotifier<bool> active = ValueNotifier<bool>(false);
      addTearDown(active.dispose);
      await show(
        tester,
        Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: active,
            child: const PersonMapPreview(relationshipId: 'r1', name: 'Meera'),
            builder: (_, bool on, Widget? child) => PageActive(active: on, child: child!),
          ),
        ),
      );
      expect(find.text('M'), findsOneWidget);
      expect(tiles.requested, isEmpty);

      active.value = true;
      await tester.pumpAndSettle();
      expect(tiles.requested, isNotEmpty);

      // Left again: a new location is not looked up on the map.
      active.value = false;
      await tester.pumpAndSettle();
      final int before = tiles.requested.length;
      repo.push(() => repo.shares['r1'] = _share(_at(28.6, 77.2, Duration.zero)));
      await tester.pumpAndSettle();
      expect(tiles.requested, hasLength(before));
      active.value = true;
      await tester.pumpAndSettle();
      expect(tiles.requested.length, greaterThan(before));
    });

    testWidgets('failing: the pin and its age stay, with why; trying again recovers', (tester) async {
      repo.shares['r1'] = _share(_here);
      tiles.failing = true;
      await show(tester, const FamilyMapScreen.family(focusedRelationshipId: 'r1'),
          people: <GuardianRelationship>[_rel('r1', 'Meera')]);
      expect(find.text(FamilyMap.tilesFailedMessage), findsOneWidget);
      expect(find.text('M'), findsOneWidget);
      expect(find.text('Last location 5 minutes ago.'), findsOneWidget);

      tiles.failing = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text(FamilyMap.tilesFailedMessage), findsNothing);
    });
  });

  group('Full map', () {
    final List<GuardianRelationship> two = <GuardianRelationship>[_rel('r1', 'Meera'), _rel('r2', 'Dev')];

    testWidgets('fits everyone; choosing one centres it; recenter returns', (tester) async {
      repo.shares.addAll(<String, ProtectedPersonLocationShare?>{'r1': _share(_here), 'r2': _share(_there)});
      await show(tester, const FamilyMapScreen.family(), people: two);
      final MapCamera all = camera(tester);
      for (final SharedLocation l in <SharedLocation>[_here, _there]) {
        expect(
          (Offset.zero & all.nonRotatedSize)
              .contains(all.latLngToScreenOffset(MapPerson(id: '', name: '', place: l).point)),
          isTrue,
        );
      }

      await tester.tap(find.bySemanticsLabel('Dev'));
      await tester.pumpAndSettle();
      expect(camera(tester).center.latitude, closeTo(_there.latitude, 0.002));
      expect(find.text('Outdated: last location 2 hours ago.'), findsOneWidget);

      await tester.drag(find.byType(FlutterMap), const Offset(150, 120));
      await tester.pumpAndSettle();
      expect(camera(tester).center.latitude, isNot(closeTo(_there.latitude, 0.002)));
      await tester.tap(find.byTooltip('Show Dev'));
      await tester.pumpAndSettle();
      expect(camera(tester).center.latitude, closeTo(_there.latitude, 0.002));

      await tester.tap(find.text('Open in Maps'));
      await tester.pump();
      expect(opened.single, mapsUri(_there));
    });

    testWidgets('someone who stops sharing loses their pin, and it is said', (tester) async {
      repo.shares['r1'] = _share(_here);
      await show(tester, const FamilyMapScreen.family(focusedRelationshipId: 'r1'),
          people: <GuardianRelationship>[_rel('r1', 'Meera')]);
      repo.push(() => repo.shares['r1'] = null);
      await tester.pumpAndSettle();
      expect(find.byType(FlutterMap), findsNothing);
      expect(find.text(PersonMapPreview.offMessage('Meera')), findsOneWidget);
    });

    testWidgets('people in one place share a pin, each with their own age', (tester) async {
      repo.shares.addAll(<String, ProtectedPersonLocationShare?>{
        'r1': _share(_here),
        'r2': _share(_at(12.9716, 77.5946, const Duration(minutes: 20))),
      });
      await show(tester, const FamilyMapScreen.family(), people: two);
      const String both = 'Meera, 5 minutes ago\nDev, 20 minutes ago';
      expect(find.text(both), findsOneWidget);
      // Tapping it picks each of them in turn.
      await tester.tap(find.text(both));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Last location 5 minutes ago.'), findsOneWidget);
    });
  });

  group('Labels', () {
    const List<String> names = <String>['Meera Nair', 'Dev', 'Asha', 'Rohan'];

    Future<void> showMap(WidgetTester tester, List<SharedLocation> places,
            {String? focusedId, double scale = 1, ValueChanged<String>? onTap, bool interactive = false}) {
      final List<MapPerson> people = <MapPerson>[
        for (final (int i, SharedLocation l) in places.indexed) MapPerson(id: '$i', name: names[i], place: l),
      ];
      return show(
        tester,
        Scaffold(
          body: Center(
            child: SizedBox(
              width: 345,
              height: 260,
              child: interactive
                  ? FamilyMap(people: people, focusedId: focusedId, onPersonTap: onTap)
                  : FamilyMap.preview(people: people, focusedId: focusedId, onPersonTap: onTap, onTap: () {}),
            ),
          ),
        ),
        textScale: scale,
      );
    }

    List<Rect> boxes(WidgetTester tester, String kind) => <Rect>[
          for (final Element e in find
              .byWidgetPredicate((Widget w) =>
                  w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(kind))
              .evaluate())
            tester.getRect(find.byElementPredicate((Element x) => x == e)),
        ];

    // Around the same few streets, in different arrangements.
    final List<List<SharedLocation>> families = <List<SharedLocation>>[
      <SharedLocation>[
        _at(51.5155, -0.1291, const Duration(minutes: 3)),
        _at(51.5080, -0.1390, const Duration(minutes: 22)),
        _at(51.5195, -0.1180, const Duration(hours: 5)),
      ],
      <SharedLocation>[
        _at(51.5155, -0.1291, const Duration(minutes: 3)),
        _at(51.5150, -0.1250, const Duration(hours: 22)),
        _at(51.5158, -0.1330, const Duration(minutes: 40)),
        _at(51.5140, -0.1291, const Duration(minutes: 40)),
      ],
      <SharedLocation>[
        _at(51.50, -0.12, const Duration(minutes: 3)),
        _at(51.52, -0.12, const Duration(minutes: 3)),
      ],
    ];
    for (final (int f, List<SharedLocation> places) in families.indexed) {
      for (final double scale in <double>[1, 2]) {
        for (final String? focused in <String?>[null, '1']) {
          testWidgets('cover no pin and no label: family $f at ${scale}x, chosen: $focused', (tester) async {
            await showMap(tester, places, scale: scale, focusedId: focused);
            final List<Rect> labels = boxes(tester, 'label-');
            final List<Rect> all = <Rect>[...boxes(tester, 'pin-'), ...labels];
            if (scale == 1) expect(labels, isNotEmpty);
            final Rect map = tester.getRect(find.byType(FamilyMap));
            for (int i = 0; i < all.length; i++) {
              for (int j = i + 1; j < all.length; j++) {
                expect(all[i].deflate(0.5).overlaps(all[j]), isFalse, reason: '${all[i]} ${all[j]}');
              }
            }
            for (final Rect l in labels) {
              expect(map.contains(l.topLeft) && map.contains(l.bottomRight), isTrue);
            }
            if (focused != null) expect(boxes(tester, 'label-1'), hasLength(1));
            expect(tester.takeException(), isNull);
          });
        }
      }
    }

    testWidgets('a tap on a pin or its label means that person', (tester) async {
      final List<String> tapped = <String>[];
      await showMap(tester, families.last, onTap: tapped.add);
      await tester.tapAt(boxes(tester, 'label-0').single.center);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('D'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(tapped, <String>['0', '1']);
    });
  });

  testWidgets('a pin named "You" keeps the person\'s own initial', (tester) async {
    await show(tester, Scaffold(
      body: FamilyMap.preview(people: <MapPerson>[
        MapPerson(id: 'me', name: 'You', avatarName: 'Kavya', place: _here),
      ]),
    ));
    expect(find.text('K'), findsOneWidget);
    expect(find.text('Y'), findsNothing);
  });

  testWidgets('people of one family never share a colour while there are enough', (tester) async {
    const List<String> family = <String>['Meera', 'Rohan', 'Kavya', 'Exp', 'Dev', 'Asha'];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: PersonTones(
        people: family,
        child: Column(children: <Widget>[for (final String n in family) PersonAvatar(name: n)]),
      ),
    ));
    final List<Color?> fills = <Color?>[
      for (final Container c in tester.widgetList<Container>(
          find.descendant(of: find.byType(PersonAvatar), matching: find.byType(Container))))
        (c.decoration! as BoxDecoration).color,
    ];
    expect(fills.toSet(), hasLength(family.length));
    expect(fills.first, PersonAvatar.toneFor('Meera').fill, reason: 'the first keeps their own');
  });

  group('Location page', () {
    testWidgets('an opened row ends above the docked button', (tester) async {
      final List<GuardianRelationship> four = <GuardianRelationship>[
        for (int i = 0; i < 4; i++) _rel('r$i', 'Person $i'),
      ];
      for (int i = 0; i < 4; i++) {
        repo.shares['r$i'] = _share(_at(51.5 + i / 100, -0.12, const Duration(minutes: 3)));
      }
      for (final Size size in const <Size>[Size(393, 852), Size(1280, 720)]) {
        for (int i = 0; i < 4; i++) {
          await show(tester, const LocationPage(), people: four, size: size);
          await tester.ensureVisible(find.text('Person $i'));
          await tester.tap(find.text('Person $i'));
          await tester.pumpAndSettle();
          expect(tester.getRect(find.byType(OpenInMapsButton)).bottom,
              lessThanOrEqualTo(size.height - DashboardLayout.floatingButtonClearance + 0.5));
        }
      }
    });

    testWidgets('one person: open from the start, and the page stays at its top', (tester) async {
      repo.shares['r1'] = _share(_here);
      await show(tester, const LocationPage(),
          people: <GuardianRelationship>[_rel('r1', 'Meera')], size: const Size(320, 640), textScale: 1.3);
      expect(find.byType(OpenInMapsButton), findsOneWidget);
      expect(tester.getTopLeft(find.text('Location')).dy, 24);
    });

    final List<GuardianRelationship> three = <GuardianRelationship>[
      _rel('r1', 'Meera'), _rel('r2', 'Dev'), _rel('r3', 'Asha'),
    ];

    for (final bool still in <bool>[false, true]) {
      testWidgets('choosing a person centres the map and opens their row (still: $still)', (tester) async {
        repo.shares.addAll(<String, ProtectedPersonLocationShare?>{'r1': _share(_here), 'r2': _share(_there)});
        await show(tester, const LocationPage(), people: three, still: still);
        expect(find.text('Open in Maps'), findsNothing);
        final double zoom = camera(tester).zoom;

        await tester.tap(find.text('Dev').last);
        if (still) {
          await tester.pump();
        } else {
          await tester.pumpAndSettle();
        }
        expect(find.text('Open in Maps'), findsOneWidget);
        expect(camera(tester).center.latitude, closeTo(_there.latitude, 0.002));
        // The others step back.
        final AnimatedOpacity other = tester.widget(
          find.ancestor(of: find.text('Meera').last, matching: find.byType(AnimatedOpacity)).first,
        );
        expect(other.opacity, lessThan(1));

        await tester.tap(find.text('Dev').last);
        await tester.pumpAndSettle();
        expect(find.text('Open in Maps'), findsNothing);
        expect(camera(tester).zoom, zoom);
      });
    }

    testWidgets('a drag on the map scrolls the page', (tester) async {
      repo.shares['r1'] = _share(_here);
      await show(tester, const LocationPage(), people: three, size: const Size(390, 500));
      final double before = tester.getTopLeft(find.byType(FlutterMap)).dy;
      await tester.drag(find.byType(FamilyMap), const Offset(0, -150));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byType(FlutterMap)).dy, lessThan(before));
    });
  });

  for (final (Size size, double scale) in <(Size, double)>[
    (const Size(320, 568), 2), (const Size(568, 320), 2), (const Size(800, 360), 1), (const Size(1280, 800), 1),
  ]) {
    testWidgets('fits ${size.width.toInt()}x${size.height.toInt()} at ${scale}x', (tester) async {
      repo.shares.addAll(<String, ProtectedPersonLocationShare?>{'r1': _share(_here), 'r2': _share(_there)});
      final List<GuardianRelationship> people = <GuardianRelationship>[
        _rel('r1', 'Meera Raghunathan-Krishnamurthy'), _rel('r2', 'Dev'),
      ];
      tiles.failing = true;
      for (final Widget screen in const <Widget>[
        LocationPage(), FamilyMapScreen.family(focusedRelationshipId: 'r1'),
      ]) {
        await show(tester, screen, people: people, size: size, textScale: scale);
        expect(tester.takeException(), isNull);
      }
      for (final String tip in <String>['Close map', 'Show Meera Raghunathan-Krishnamurthy']) {
        expect(tester.getSize(find.byTooltip(tip)).shortestSide, greaterThanOrEqualTo(48));
      }
    });
  }

  test('accuracy is a distance in words', () {
    expect(LocationText.accuracy(_at(1, 2, Duration.zero, accuracy: null)), isNull);
    expect(LocationText.accuracy(_at(1, 2, Duration.zero, accuracy: 0.2)), contains('1 metres'));
    expect(LocationText.accuracy(_at(1, 2, Duration.zero, accuracy: 2400)), contains('2.4 km'));
  });
}
