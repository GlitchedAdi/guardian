// A shared photo: its own shape, larger on tap, and gone when it's taken back.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/widgets.dart';
import 'package:guardian/features/dashboard/presentation/pages/profile_page.dart';
import 'package:guardian/features/dashboard/presentation/widgets/dashboard_page_frame.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/photos/photos.dart';
import 'package:guardian/features/photos/presentation/shared_photo_view.dart';
import 'package:guardian/features/protected/presentation/pages/protected_camera_page.dart';

import 'support/family_app.dart';
import 'support/family_fakes.dart';

Future<Uint8List> _png(int width, int height) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(const Color(0xFF336699), BlendMode.src);
  final ui.Image image = await recorder.endRecording().toImage(width, height);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

Future<void> _decode(WidgetTester tester) async {
  for (int i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
}

void main() {
  for (final bool still in <bool>[false, true]) {
    testWidgets('own shape; a tap shows it whole; taking it back closes it (still: $still)', (tester) async {
      final Uint8List bytes = (await tester.runAsync(() => _png(300, 600)))!;
      final ValueNotifier<SharedPhoto?> photo =
          ValueNotifier<SharedPhoto?>(SharedPhoto(bytes: bytes, takenAt: DateTime(2026)));
      addTearDown(photo.dispose);
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        builder: (BuildContext context, Widget? child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still), child: child!),
        home: Scaffold(
          body: ValueListenableBuilder<SharedPhoto?>(
            valueListenable: photo,
            builder: (_, SharedPhoto? p, _) => Column(children: <Widget>[
              // The same photo twice, as on two pages.
              if (p != null) SharedPhotoView(photo: p, label: 'Photo from Meera', maxHeight: 200),
              if (p != null) SharedPhotoView(photo: p, label: 'Again', maxHeight: 100),
            ]),
          ),
        ),
      ));
      await _decode(tester);
      expect(tester.getSize(find.byType(ClipRRect).first), const Size(100, 200));

      await tester.tap(find.byType(SharedPhotoView).first);
      if (still) {
        await tester.pump();
        await tester.pump();
      } else {
        await tester.pumpAndSettle();
      }
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tap(find.byTooltip('Close photo'));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);

      await tester.tap(find.byType(SharedPhotoView).first);
      await tester.pumpAndSettle();
      photo.value = null;
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  Finder on(Type page, String label) => find.descendant(
      of: find.byType(page), matching: find.widgetWithText(GuardianButton, label));

  for (final Size size in const <Size>[Size(393, 852), Size(1280, 720)]) {
    testWidgets('Camera actions end above the docked button at ${size.width.toInt()}', (tester) async {
      final Uint8List bytes = (await tester.runAsync(() => _png(300, 600)))!;
      final double limit = size.height - DashboardLayout.floatingButtonClearance + 0.5;
      final FamilyApp guardian = FamilyApp();
      guardian.photos.latest['r1'] = SharedPhoto(bytes: bytes, takenAt: DateTime.now());
      await guardian.pump(tester, size: size);
      await FamilyApp.goTo(tester, 'Camera');
      await _decode(tester);
      final Rect ask = tester.getRect(on(CameraPage, 'Ask for a photo'));
      expect(ask.bottom, lessThanOrEqualTo(limit));
      expect(ask.top, greaterThan(size.height / 2), reason: 'within reach of a thumb');

      await tester.pumpWidget(const SizedBox());
      final FamilyApp protected = FamilyApp(asGuardian: false)
        ..photoSource = FakePhotoSource(photo: SharedPhoto(bytes: bytes, takenAt: DateTime.now()));
      await protected.pump(tester, size: size);
      await FamilyApp.goTo(tester, 'Camera');
      await tester.tap(on(ProtectedCameraPage, 'Take a photo'));
      await tester.pumpAndSettle();
      await _decode(tester);
      expect(find.text('This photo will be shared with Arjun.'), findsOneWidget);
      expect(tester.getRect(find.text('Don\'t send it')).bottom, lessThanOrEqualTo(limit));
      await tester.tap(find.text('Don\'t send it'));
      await tester.pumpAndSettle();
      expect(find.text('Send photo'), findsNothing);
    });
  }

  testWidgets('on its side, saying no to a photo is not under the docked button', (tester) async {
    const Size size = Size(852, 393);
    final FamilyApp app = FamilyApp(asGuardian: false);
    app.photos.requests['r1'] = PhotoRequest(status: PhotoRequestStatus.pending, requestedAt: DateTime.now());
    await app.pump(tester, size: size);
    await FamilyApp.goTo(tester, 'Camera');
    final Finder no = find.descendant(of: find.byType(ProtectedCameraPage), matching: find.text('Not now'));
    expect(no.hitTestable(), findsOneWidget);
    await tester.tap(no);
    await tester.pumpAndSettle();
    expect(app.photos.calls, contains('decline:r1'));
  });

  testWidgets('people in one family never share a colour', (tester) async {
    final FamilyApp app = FamilyApp(connections: <GuardianRelationship>[
      for (final String name in <String>['Meera', 'Rohan', 'Kavya', 'Dev'])
        connection(name, protectedName: name),
    ]);
    await app.pump(tester);
    final Set<Color?> fills = <Color?>{
      for (final String name in <String>['Meera', 'Rohan', 'Kavya', 'Dev'])
        (tester
                .widget<Container>(find
                    .descendant(
                        of: find
                            .byWidgetPredicate((Widget w) => w is PersonAvatar && w.name == name, skipOffstage: false)
                            .first,
                        matching: find.byType(Container, skipOffstage: false),
                        skipOffstage: false)
                    .first)
                .decoration! as BoxDecoration)
            .color,
    };
    expect(fills, hasLength(4));
  });
}
