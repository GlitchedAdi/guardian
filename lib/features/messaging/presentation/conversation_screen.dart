import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/providers/auth_providers.dart';
import '../../family/models/models.dart';
import '../../family/providers/family_providers.dart';
import 'conversation_view.dart';

/// A conversation as its own screen (the protected person, or a guardian
/// with several people).
class ConversationScreen extends ConsumerWidget {
  const ConversationScreen({super.key, required this.relationshipId});

  final String relationshipId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? uid = ref.watch(currentAppUserProvider).value?.uid;
    final AsyncValue<GuardianRelationship?> connection =
        ref.watch(relationshipByIdProvider(relationshipId));
    final GuardianRelationship? r = connection.value;
    final bool open = uid != null && r != null && r.status == RelationshipStatus.accepted;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        titleSpacing: ModalRoute.of(context)?.canPop ?? false ? 0 : AppSpacing.xl,
        title: open
            ? Row(
                children: <Widget>[
                  PersonAvatar(name: r.otherPersonName(uid), size: PersonAvatar.small),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Text(r.otherPerson(uid), maxLines: 2)),
                  const SizedBox(width: AppSpacing.md),
                ],
              )
            : const Text('Messages'),
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: open
                ? ConversationView(relationshipId: relationshipId, otherPerson: r.otherPerson(uid))
                : connection.isLoading || uid == null
                    ? Center(child: Text('Loading messages…', style: context.textTheme.bodyMedium))
                    : const Center(
                        child: EmptyState(
                          icon: Icons.link_off_rounded,
                          title: 'This conversation isn\'t available',
                          message: 'You\'re no longer connected to this person.',
                        ),
                      ),
          ),
        ),
      ),
    );
  }
}
