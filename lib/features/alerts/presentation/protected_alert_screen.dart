import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../family/models/models.dart';
import '../../family/providers/family_providers.dart';
import '../../location/providers/location_providers.dart';
import 'alert_composer.dart';

/// The protected person alerts everyone who protects them, on its own route.
class ProtectedAlertScreen extends StatelessWidget {
  const ProtectedAlertScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          leading: BackButton(
            style: IconButton.styleFrom(
              minimumSize: const Size(48, 48),
              visualDensity: VisualDensity.standard,
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: const ProtectedAlertForm(title: 'Send an alert'),
            ),
          ),
        ),
      );
}

/// A message is already filled in and everyone already chosen, so it takes
/// one press. Fills the space it is given.
class ProtectedAlertForm extends ConsumerWidget {
  const ProtectedAlertForm({super.key, this.title = 'Alert', this.bottomClearance = AppSpacing.xl});

  final String title;

  /// Space kept free at the bottom (the docked Guardian button).
  final double bottomClearance;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<GuardianRelationship>> guardians = ref.watch(myGuardiansProvider);
    final List<GuardianRelationship>? list = guardians.value;
    if (list != null && list.isNotEmpty) {
      return AlertComposer(
        title: title,
        bottomClearance: bottomClearance,
        recipients: list,
        initialMessage: 'I need help',
        suggestions: const <String>['I need help', 'Call me now', 'Please come and get me'],
        // Paused is not sharing: an alert then takes a location only if they
        // turn that on here.
        includeLocation: list.any(
          (GuardianRelationship r) => switch (ref.watch(protectedPersonShareProvider(r.id)).value) {
            final share? => !share.paused,
            null => false,
          },
        ),
      );
    }
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.xl, AppSpacing.xl, bottomClearance),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          PageHeader(title: title),
          const SizedBox(height: AppSpacing.xl),
          if (list != null)
            const EmptyState(
              compact: true,
              icon: Icons.group_outlined,
              title: 'No guardian connected',
              message: 'There\'s no one to alert yet. In an emergency, call your local emergency services.',
            )
          else if (guardians.hasError)
            ErrorState(
              title: 'Couldn\'t load your guardian',
              message: 'If you need help now, call them or your local emergency services.',
              onRetry: () => ref.invalidate(myGuardiansProvider),
            )
          else
            // Static: this page may be waiting out of view.
            Text('Loading…', style: context.textTheme.bodyLarge),
        ],
      ),
    );
  }
}
