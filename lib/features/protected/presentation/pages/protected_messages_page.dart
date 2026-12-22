import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../dashboard/presentation/widgets/dashboard_page_frame.dart';
import '../../../family/models/models.dart';
import '../../../family/providers/family_providers.dart';
import '../../../messaging/presentation/conversation_row.dart';
import '../../../messaging/presentation/conversation_view.dart';
import '../../../sharing/sharing.dart';

/// Conversations with the people who protect you. One guardian: straight to
/// their conversation. Several: who to talk to.
class ProtectedMessagesPage extends ConsumerWidget {
  const ProtectedMessagesPage({super.key});

  /// With less height (landscape, the keyboard), the conversation matters
  /// more than whose it is.
  static const double _heightForHeader = 440;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<GuardianRelationship>> state = ref.watch(protectedByProvider);
    final List<GuardianRelationship>? guardians = state.value;

    if (guardians != null && guardians.length == 1) {
      final GuardianRelationship r = guardians.single;
      final String who = r.otherPerson(r.protectedPersonUid);
      return DashboardPageFrame(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints space) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (space.maxHeight >= _heightForHeader)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    DashboardLayout.gutter,
                    AppSpacing.lg,
                    DashboardLayout.gutter,
                    AppSpacing.md,
                  ),
                  child: Row(
                    children: <Widget>[
                      PersonAvatar(name: r.otherPersonName(r.protectedPersonUid)),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(who, style: context.textTheme.headlineMedium),
                        ),
                      ),
                    ],
                  ),
                ),
              // Keyed, so what's being typed survives the heading going away.
              Expanded(
                key: ValueKey<String>(r.id),
                child: ConversationView(
                  relationshipId: r.id,
                  otherPerson: who,
                  bottomClearance: DashboardLayout.floatingButtonClearance - AppSpacing.xs,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return DashboardPageFrame(
      child: DashboardScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const PageHeader(title: 'Messages'),
            const SizedBox(height: AppSpacing.lg),
            if (guardians == null && state.hasError)
              ErrorState(
                title: 'Couldn\'t load your conversations',
                message: 'Check your connection and try again.',
                onRetry: () => ref.invalidate(myGuardianRelationshipProvider),
              )
            else if (guardians == null)
              Text('Loading conversations…', style: context.textTheme.bodyLarge)
            else if (guardians.isEmpty)
              const EmptyState(
                compact: true,
                icon: Icons.chat_bubble_outline_rounded,
                title: 'No one to message yet',
                message: 'Your conversation appears here once a guardian is connected.',
              )
            else
              for (final GuardianRelationship r in guardians)
                ConversationRow(connection: r, me: r.protectedPersonUid),
          ],
        ),
      ),
    );
  }
}
