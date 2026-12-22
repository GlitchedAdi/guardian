import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/person_avatar.dart';
import '../../alerts/presentation/incoming_alert_banner.dart';
import '../../auth/providers/auth_providers.dart';
import '../../background_alerts/presentation/background_alerts_runner.dart';
import '../../battery/presentation/battery_control.dart';
import '../../location/presentation/guardian_location_section.dart';
import '../../location/presentation/protected_location_control.dart';
import '../models/models.dart';
import '../providers/family_providers.dart';

/// Around every signed-in family screen, so that whichever one is open:
/// - an incoming alert is seen;
/// - what someone chose to share keeps being sent, to each of their guardians
///   and, for a guardian, to the people they protect;
/// - alerts keep reaching this phone once Guardian is closed, if they chose so.
class FamilyShell extends ConsumerWidget {
  const FamilyShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<GuardianRelationship> guardians =
        ref.watch(myGuardiansProvider).value ?? const <GuardianRelationship>[];
    final List<(DateTime, String?)> people = <(DateTime, String?)>[
      for (final GuardianRelationship r in guardians) (r.createdAt, r.otherPersonName(r.protectedPersonUid)),
      for (final GuardianRelationship r
          in ref.watch(guardianRelationshipsProvider).value ?? const <GuardianRelationship>[])
        (r.createdAt, r.otherPersonName(r.guardianUid)),
    ]..sort(((DateTime, String?) a, (DateTime, String?) b) => a.$1.compareTo(b.$1));
    return PersonTones(
      // Oldest first, so nobody's colour changes when someone new connects.
      people: <String?>[
        for (final (DateTime, String?) p in people) p.$2,
        ref.watch(currentUserDisplayNameProvider),
      ],
      child: Column(
        children: <Widget>[
          const GuardianLocationRunner(key: ValueKey<String>('guardian-location')),
          const BackgroundAlertsRunner(key: ValueKey<String>('background-alerts')),
          for (final GuardianRelationship r in guardians) ...<Widget>[
            ProtectedLocationRunner(key: ValueKey<String>('location-${r.id}'), relationshipId: r.id),
            BatteryRunner(key: ValueKey<String>('battery-${r.id}'), relationshipId: r.id),
          ],
          // Keyed: the screens keep their state when guardians come and go.
          Expanded(key: const ValueKey<String>('screens'), child: WithIncomingAlerts(child: child)),
        ],
      ),
    );
  }
}
