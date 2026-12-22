import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../family/models/models.dart';
import '../../family/providers/family_providers.dart';
import '../../messaging/messaging.dart';
import 'halo_shell.dart';
import 'pages/activity_page.dart';
import 'pages/home_page.dart';
import 'pages/location_page.dart';
import 'pages/profile_page.dart';
import 'pages/sos_page.dart';
import 'widgets/guardian_halo.dart';

/// The guardian's dashboard: the shared [HaloShell] with the guardian's pages.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<GuardianRelationship> people =
        ref.watch(guardianRelationshipsProvider).value ?? const <GuardianRelationship>[];
    return HaloShell(
      unread: <int>[
        for (final GuardianRelationship r in people) ref.watch(unreadMessagesProvider(r.id)),
      ].fold(0, (int sum, int count) => sum + count),
      pages: const <HaloItem, Widget>{
        HaloItem.home: HomePage(),
        HaloItem.location: LocationPage(),
        HaloItem.messages: MessagesPage(),
        HaloItem.camera: CameraPage(),
        HaloItem.alert: AlertPage(),
      },
    );
  }
}
