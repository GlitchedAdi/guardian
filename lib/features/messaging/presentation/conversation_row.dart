import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../family/models/models.dart';
import '../../location/providers/location_providers.dart';
import '../messaging.dart';

/// One conversation in a list, from either side: who, the last message, and
/// below it when that was and how many are new (in words, not only colour).
class ConversationRow extends ConsumerWidget {
  const ConversationRow({super.key, required this.connection, required this.me});

  final GuardianRelationship connection;

  /// The signed-in person's uid.
  final String me;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TextTheme textTheme = context.textTheme;
    final int unread = ref.watch(unreadMessagesProvider(connection.id));
    final AsyncValue<List<FamilyMessage>> thread =
        ref.watch(messagesProvider((relationshipId: connection.id, limit: messagePageSize)));
    final FamilyMessage? last = thread.value?.firstOrNull;
    final String preview = last != null
        ? '${last.senderUid == me ? 'You: ' : ''}${last.text}'
        : thread.hasValue
            ? 'No messages yet'
            : thread.hasError
                ? 'Couldn\'t load messages'
                : 'Loading…';
    final String? when = last == null
        ? null
        : last.pending || last.sentAt == null
            ? 'Sending…'
            : _when(last.sentAt!, ref.watch(locationClockProvider)());

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: MergeSemantics(
        child: Semantics(
          button: true,
          child: FocusRing(
            borderRadius: AppBorderRadius.card,
            child: GuardianCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              onTap: () => context.pushNamed(
                'conversation',
                pathParameters: <String, String>{'id': connection.id},
              ),
              child: Row(
                children: <Widget>[
                  PersonAvatar(name: connection.otherPersonName(me), size: 56),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(connection.otherPerson(me), style: textTheme.titleLarge),
                        Text(
                          preview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyLarge?.copyWith(
                            color: unread > 0 ? AppColors.textPrimary : AppColors.textSecondary,
                          ),
                        ),
                        if (when != null || unread > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: AppSpacing.xxs),
                            child: Wrap(
                              spacing: AppSpacing.sm,
                              children: <Widget>[
                                if (when != null)
                                  Text(
                                    when,
                                    style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
                                  ),
                                if (unread > 0)
                                  Text(
                                    '$unread new',
                                    style: textTheme.titleSmall?.copyWith(color: AppColors.primary),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _when(DateTime at, DateTime now) {
    if (DateUtils.isSameDay(at, now)) return DateFormat.jm().format(at);
    if (DateUtils.isSameDay(at, DateTime(now.year, now.month, now.day - 1))) return 'Yesterday';
    return (at.year == now.year ? DateFormat.MMMd() : DateFormat.yMMMd()).format(at);
  }
}
