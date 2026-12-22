import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../family/models/models.dart';
import '../../../family/providers/family_providers.dart';
import '../../../messaging/presentation/conversation_row.dart';
import '../../../messaging/presentation/conversation_view.dart';
import '../widgets/dashboard_page_frame.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MessagesPage — conversations with the people this guardian protects.
// One person: their conversation, straight away. Several: a list of people.
// ─────────────────────────────────────────────────────────────────────────────
class MessagesPage extends ConsumerWidget {
  const MessagesPage({super.key});

  static const double _heightForHeader = 440;

  static const EdgeInsets _headerPadding = EdgeInsets.fromLTRB(
    DashboardLayout.gutter,
    DashboardLayout.gutter,
    DashboardLayout.gutter,
    AppSpacing.xs,
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<GuardianRelationship>> family = ref.watch(guardianRelationshipsProvider);
    final List<GuardianRelationship>? people = family.value;

    if (people != null && people.length == 1) {
      final GuardianRelationship r = people.single;
      final String name = r.otherPerson(r.guardianUid);
      return DashboardPageFrame(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints space) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Little height left (landscape, keyboard open, an alert at
              // large text): the conversation matters more than its title.
              if (space.maxHeight >= _heightForHeader)
                Padding(
                  padding: _headerPadding,
                  child: Row(
                    children: <Widget>[
                      PersonAvatar(name: r.otherPersonName(r.guardianUid)),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Semantics(
                          header: true,
                          // A long name must leave room for the conversation.
                          child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor: 1.4,
                            child: Text(name, style: context.textTheme.headlineMedium),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              // Keyed, so what's being typed survives the title going away.
              Expanded(
                key: ValueKey<String>(r.id),
                child: ConversationView(
                  relationshipId: r.id,
                  otherPerson: name,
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
            if (people == null && family.hasError)
              ErrorState(
                title: 'Couldn\'t load your conversations',
                message: 'Check your connection and try again.',
                onRetry: () => ref.invalidate(guardianRelationshipsProvider),
              )
            else if (people == null)
              Text('Loading conversations…', style: context.textTheme.bodyLarge)
            else if (people.isEmpty)
              const EmptyState(
                compact: true,
                icon: Icons.chat_bubble_outline_rounded,
                title: 'No one to message yet',
                message: 'Conversations appear here once someone you protect is connected.',
              )
            else
              for (final GuardianRelationship r in people)
                ConversationRow(connection: r, me: r.guardianUid),
          ],
        ),
      ),
    );
  }
}
