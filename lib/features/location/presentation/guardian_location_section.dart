import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../family/models/models.dart';
import '../../family/presentation/family_page.dart';
import '../../family/providers/family_providers.dart';
import '../models/location_models.dart';
import '../providers/location_providers.dart';
import 'location_text.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Guardian Home: "Share my location". One deliberate share, once, with the
// people this guardian protects (their accepted relationships). Nothing
// repeats and nothing runs in the background; the last share is shown with
// its age. Hidden when there is no one to share with.
// ─────────────────────────────────────────────────────────────────────────────
class GuardianLocationSection extends ConsumerStatefulWidget {
  const GuardianLocationSection({super.key});

  static const String explanation =
      'Share where you are with the people you protect. It\'s sent once, when '
      'you choose; Guardian doesn\'t share your location automatically.';

  @override
  ConsumerState<GuardianLocationSection> createState() => _GuardianLocationSectionState();
}

class _GuardianLocationSectionState extends ConsumerState<GuardianLocationSection> {
  bool _sharing = false;
  int? _sharedWith;
  LocationFailure? _problem;

  Future<void> _share(List<String> relationshipIds) async {
    setState(() {
      _sharing = true;
      _sharedWith = null;
      _problem = null;
    });
    try {
      await ref.read(guardianLocationSharerProvider).share(relationshipIds);
      _done(sharedWith: relationshipIds.length);
    } on LocationException catch (error) {
      _done(problem: error.failure);
    } catch (_) {
      _done(problem: LocationFailure.writeFailed);
    }
  }

  void _done({int? sharedWith, LocationFailure? problem}) {
    if (!mounted) return;
    setState(() {
      _sharing = false;
      _sharedWith = sharedWith;
      _problem = problem;
    });
  }

  Future<void> _openSettings(LocationFailure failure) async {
    final source = ref.read(deviceLocationSourceProvider);
    await (failure == LocationFailure.servicesDisabled
        ? source.openLocationSettings()
        : source.openAppSettings());
  }

  @override
  Widget build(BuildContext context) {
    final List<GuardianRelationship> family =
        ref.watch(guardianRelationshipsProvider).value ?? const <GuardianRelationship>[];
    if (family.isEmpty) return const SizedBox.shrink();

    final List<String> ids = <String>[for (final GuardianRelationship r in family) r.id];
    // The same fix goes to everyone at once; the newest stored one is the
    // last share.
    SharedLocation? last;
    for (final String id in ids) {
      final SharedLocation? l = ref.watch(guardianSharedLocationProvider(id)).value;
      if (l != null && (last == null || l.recordedAt.isAfter(last.recordedAt))) last = l;
    }
    final DateTime now = ref.watch(locationClockProvider)();
    final textTheme = context.textTheme;
    final LocationFailure? problem = _problem;
    final int? sharedWith = _sharedWith;
    final bool needsSettings = problem == LocationFailure.permissionDeniedForever ||
        problem == LocationFailure.servicesDisabled;

    // 48dp controls on every platform, as in the family panel.
    return Theme(
      data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const SectionHeader(title: 'Your location'),
            const SizedBox(height: AppSpacing.sm),
            Text(
              GuardianLocationSection.explanation,
              style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              last == null
                  ? 'You haven\'t shared your location.'
                  : 'Last shared ${LocationText.age(last.recordedAt, now)}.',
              style: textTheme.bodyLarge,
            ),
            const SizedBox(height: AppSpacing.md),
            GuardianButton(
              label: 'Share my location',
              icon: busyIndicator(_sharing) ?? const Icon(Icons.near_me_outlined, size: 18),
              variant: GuardianButtonVariant.outlined,
              expanded: true,
              onPressed: _sharing ? null : () => _share(ids),
            ),
            if (sharedWith != null) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              FamilyNotice(
                icon: Icons.check_circle_outline_rounded,
                message: 'Location shared with $sharedWith '
                    '${sharedWith == 1 ? 'family member' : 'family members'}. '
                    'It won\'t update unless you share again.',
              ),
            ],
            if (problem != null) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              FamilyNotice(message: LocationText.failure(problem), isError: true),
              if (needsSettings)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xs),
                  child: Center(
                    child: TextButton(
                      onPressed: () => _openSettings(problem),
                      child: Text(problem == LocationFailure.servicesDisabled
                          ? 'Open location settings'
                          : 'Open app settings'),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
