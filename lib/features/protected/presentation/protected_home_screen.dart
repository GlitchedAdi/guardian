import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../dashboard/presentation/halo_shell.dart';
import '../../dashboard/presentation/widgets/guardian_halo.dart';
import '../../family/models/models.dart';
import '../../messaging/messaging.dart';
import '../../sharing/sharing.dart';
import 'pages/protected_alert_page.dart';
import 'pages/protected_camera_page.dart';
import 'pages/protected_home_page.dart';
import 'pages/protected_location_page.dart';
import 'pages/protected_messages_page.dart';

/// The protected person's side of Guardian: the same wheel as a guardian, with
/// their own pages. What they share is chosen on SharingScreen, one tap from
/// Settings.
class ProtectedHomeScreen extends ConsumerWidget {
  const ProtectedHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<GuardianRelationship> guardians =
        ref.watch(protectedByProvider).value ?? const <GuardianRelationship>[];
    return Theme(
      // 48dp controls on every platform (desktop's compact density would
      // shrink them to 40).
      data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
      child: HaloShell(
        unread: <int>[
          for (final GuardianRelationship r in guardians) ref.watch(unreadMessagesProvider(r.id)),
        ].fold(0, (int sum, int count) => sum + count),
        pages: const <HaloItem, Widget>{
          HaloItem.home: ProtectedHomePage(),
          HaloItem.location: ProtectedLocationPage(),
          HaloItem.messages: ProtectedMessagesPage(),
          HaloItem.camera: ProtectedCameraPage(),
          HaloItem.alert: ProtectedAlertPage(),
        },
      ),
    );
  }
}
