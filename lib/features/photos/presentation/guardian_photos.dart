import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../family/models/models.dart';
import '../../family/presentation/family_page.dart';
import '../../location/presentation/location_text.dart';
import '../../location/providers/location_providers.dart';
import '../photos.dart';
import 'camera_layout.dart';
import 'shared_photo_view.dart';

/// One protected person on the Camera page: the latest photo they chose to
/// send, and asking for a new one. With [onToggle] it is one card of several
/// that opens in place; without, it has the page to itself, between [top] and
/// [bottom].
class PersonPhoto extends ConsumerStatefulWidget {
  const PersonPhoto({super.key, required this.connection, this.expanded = true, this.onToggle, this.top, this.bottom});

  final GuardianRelationship connection;
  final bool expanded;
  final ValueChanged<bool>? onToggle;
  final Widget? top;
  final Widget? bottom;

  @override
  ConsumerState<PersonPhoto> createState() => _PersonPhotoState();
}

class _PersonPhotoState extends ConsumerState<PersonPhoto> {
  bool _asking = false;
  bool _failed = false;

  /// Counts requests the server confirmed, for the pulse.
  int? _asked;

  Future<void> _ask() async {
    setState(() {
      _asking = true;
      _failed = false;
    });
    bool failed = false;
    try {
      await ref.read(photoRepositoryProvider).request(widget.connection.id);
    } catch (_) {
      failed = true;
    }
    if (mounted) {
      setState(() {
        _asking = false;
        _failed = failed;
        if (!failed) _asked = (_asked ?? 0) + 1;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = context.textTheme;
    final GuardianRelationship r = widget.connection;
    final String who = r.otherPerson(r.guardianUid);
    final AsyncValue<PhotoRequest?> request = ref.watch(photoRequestProvider(r.id));
    final AsyncValue<SharedPhoto?> latest = ref.watch(latestPhotoProvider(r.id));
    final DateTime now = ref.watch(locationClockProvider)();
    final SharedPhoto? photo = latest.value;
    final PhotoRequest? asked = request.value;
    final bool waiting = asked?.status == PhotoRequestStatus.pending;

    final String state = switch (asked?.status) {
      PhotoRequestStatus.pending when asked!.requestedAt != null =>
        'You asked ${LocationText.age(asked.requestedAt!, now)}.',
      PhotoRequestStatus.pending => 'Asking…',
      PhotoRequestStatus.declined => 'They chose not to send a photo when you last asked.',
      _ when latest.hasError || request.hasError => 'Couldn\'t load photos. Check your connection.',
      PhotoRequestStatus.sent when photo == null && latest.hasValue => 'There\'s no photo to see right now.',
      _ when photo == null && latest.hasValue => 'No photo sent yet.',
      _ => '',
    };
    final String? taken = photo == null ? null : 'Photo taken ${LocationText.age(photo.takenAt, now)}.';
    final TextStyle? line = textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary);

    final ValueChanged<bool>? onToggle = widget.onToggle;
    final Widget person = Row(
      children: <Widget>[
        PersonAvatar(name: r.otherPersonName(r.guardianUid), size: 56),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (onToggle == null)
                Semantics(header: true, child: Text(who, style: textTheme.titleLarge))
              else
                Text(who, style: textTheme.titleLarge),
              if (taken != null) Text(taken, style: line),
              if (state.isNotEmpty && (onToggle != null || photo == null)) Text(state, style: line),
            ],
          ),
        ),
      ],
    );

    final Widget? picture = photo == null
        ? null
        : SharedPhotoView(
            photo: photo,
            label: 'Photo from $who, ${LocationText.age(photo.takenAt, now)}',
            maxHeight: SharedPhotoView.heightLeft(context, rest: onToggle == null ? 450 : 360),
          );
    final Widget ask = SuccessPulse(
      trigger: _asked,
      color: AppColors.primary,
      borderRadius: AppBorderRadius.card,
      child: GuardianButton(
        label: waiting ? 'Photo requested' : 'Ask for a photo',
        icon: Icon(waiting ? Icons.hourglass_bottom_rounded : Icons.photo_camera_rounded),
        size: GuardianButtonSize.large,
        expanded: true,
        isLoading: _asking,
        onPressed: waiting || !request.hasValue ? null : _ask,
      ),
    );
    const Widget failed =
        FamilyNotice(message: 'Couldn\'t confirm your request was sent. Try again.', isError: true);

    if (onToggle != null) {
      return ExpandableCard(
        header: person,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (picture != null) ...<Widget>[picture, const SizedBox(height: AppSpacing.md)],
            ask,
            if (_failed) ...<Widget>[const SizedBox(height: AppSpacing.sm), failed],
          ],
        ),
        expanded: widget.expanded,
        onToggle: onToggle,
      );
    }
    return CameraLayout(
      content: <Widget>[
        ?widget.top,
        person,
        if (picture != null) ...<Widget>[
          const SizedBox(height: AppSpacing.lg),
          picture,
          // Here it moves neither the photo nor the button when it changes.
          if (state.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Text(state, style: line),
          ],
        ],
        if (widget.bottom case final Widget bottom?) ...<Widget>[
          const SizedBox(height: AppSpacing.md),
          bottom,
        ],
        if (_failed) ...<Widget>[const SizedBox(height: AppSpacing.md), failed],
      ],
      actions: <Widget>[ask],
    );
  }
}
