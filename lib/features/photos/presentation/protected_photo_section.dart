import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../dashboard/presentation/widgets/page_active.dart';
import '../../family/models/models.dart';
import '../../family/presentation/family_page.dart';
import '../../family/services/confirmed_write.dart';
import '../../location/presentation/location_text.dart';
import '../../location/providers/location_providers.dart';
import '../photos.dart';
import 'camera_layout.dart';
import 'shared_photo_view.dart';

/// Which part of photos a screen shows.
enum PhotoScope {
  /// A request to answer, or else the photo the guardian has.
  all,

  /// Home: only a request, and what came of answering it here.
  request,

  /// Sharing: only the photo the guardian has.
  shared,

  /// The Camera page: everything, and sending a photo nobody asked for.
  camera,
}

// ─────────────────────────────────────────────────────────────────────────────
// The protected person's side of photos: answer a request, or take back the
// last photo. Guardian never opens the camera by itself; the photo is shown
// before it is sent. Renders nothing when there is nothing to decide, except
// on the Camera page.
// ─────────────────────────────────────────────────────────────────────────────
class ProtectedPhotoSection extends ConsumerStatefulWidget {
  const ProtectedPhotoSection({
    super.key,
    required this.connection,
    this.named = false,
    this.scope = PhotoScope.all,
    this.pageHeader,
  });

  final GuardianRelationship connection;

  /// Says which guardian it's for, when there are several.
  final bool named;
  final PhotoScope scope;

  /// Given, this is the whole Camera page: the header, then the photo, with
  /// its buttons kept just above the docked Guardian button.
  final Widget? pageHeader;

  @override
  ConsumerState<ProtectedPhotoSection> createState() => _ProtectedPhotoSectionState();
}

class _ProtectedPhotoSectionState extends ConsumerState<ProtectedPhotoSection> {
  bool _busy = false;
  SharedPhoto? _preview;
  PhotoProblem? _cameraProblem;
  String? _problem;

  /// Sent from here during this visit: say so before it leaves the home page.
  bool _sent = false;

  String get _id => widget.connection.id;

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _problem = null;
      _cameraProblem = null;
    });
    String? problem;
    try {
      await action();
    } on PhotoException catch (error) {
      _cameraProblem = error.problem;
      problem = switch (error.problem) {
        PhotoProblem.noCamera => 'There\'s no camera Guardian can use on this device.',
        PhotoProblem.noPermission =>
          'Guardian isn\'t allowed to use the camera. You can allow it in your device settings.',
        PhotoProblem.unreadable => 'That photo couldn\'t be read. Take another one.',
        PhotoProblem.tooLarge => 'That photo is too large to send. Take another one.',
      };
    } on WriteException catch (error) {
      problem = error.failure == WriteFailure.unconfirmed
          ? 'Couldn\'t confirm that with the server. It will finish when you\'re back online.'
          : 'That didn\'t work. Try again.';
    } catch (_) {
      problem = 'That didn\'t work. Try again.';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _problem = problem;
      });
    }
  }

  Future<void> _take() => _run(() async {
        final SharedPhoto? photo = await ref.read(photoSourceProvider).take();
        if (photo != null && mounted) setState(() => _preview = photo);
      });

  Future<void> _send(SharedPhoto photo, bool answering) => _run(() async {
        try {
          await ref.read(photoRepositoryProvider).send(_id, photo, answering: answering);
        } on WriteException catch (error) {
          // On its way: from here only "Remove this photo" can take it back.
          if (error.failure == WriteFailure.unconfirmed) _clearPreview();
          rethrow;
        }
        if (mounted) setState(() => _sent = true);
        _clearPreview();
      });

  Future<void> _remove() => _run(() async {
        await ref.read(photoRepositoryProvider).removeLatest(_id);
        if (mounted) setState(() => _sent = false);
      });

  void _clearPreview() {
    if (!mounted) return;
    ref.invalidate(lostPhotoProvider);
    setState(() => _preview = null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Pages stay mounted: once they've moved on, home has nothing more to say.
    if (!PageActive.of(context)) _sent = false;
  }

  @override
  Widget build(BuildContext context) {
    final PhotoScope scope = widget.scope;
    final PhotoRequest? request =
        scope == PhotoScope.shared ? null : ref.watch(photoRequestProvider(_id)).value;
    final AsyncValue<SharedPhoto?> latestState = ref.watch(latestPhotoProvider(_id));
    final bool asked = request?.status == PhotoRequestStatus.pending;
    // A photo taken as the system closed Guardian. With several guardians and
    // nobody asking, there's no telling who it was for.
    final bool mayRecover = asked || (scope == PhotoScope.camera && !widget.named);
    final SharedPhoto? preview = _preview ?? (mayRecover ? ref.watch(lostPhotoProvider).value : null);
    // Home shows the photo only when it was sent from there just now, or when
    // what happened to it still needs saying.
    final SharedPhoto? latest =
        scope != PhotoScope.request || _sent || _problem != null ? latestState.value : null;
    final bool camera = scope == PhotoScope.camera;
    if (!asked && preview == null && latest == null && _problem == null && !camera) {
      return const SizedBox.shrink();
    }

    final TextTheme textTheme = context.textTheme;
    final TextStyle? quiet = textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary);
    final DateTime now = ref.watch(locationClockProvider)();
    final String who = widget.connection.otherPerson(widget.connection.protectedPersonUid);
    final bool hasCamera = ref.watch(photoSourceProvider).hasCamera;
    final double room = SharedPhotoView.heightLeft(context, rest: 440);
    const Icon cameraIcon = Icon(Icons.photo_camera_outlined, size: 24);

    // What it is about, then what can be done about it.
    final List<Widget> body;
    final List<Widget> actions;
    if (preview != null) {
      body = <Widget>[
        SharedPhotoView(photo: preview, label: 'The photo you just took', maxHeight: room),
      ];
      actions = <Widget>[
        Text('This photo will be shared with $who.', style: textTheme.titleMedium),
        const SizedBox(height: AppSpacing.md),
        GuardianButton(
          label: 'Send photo',
          expanded: true,
          size: GuardianButtonSize.large,
          isLoading: _busy,
          onPressed: () => _send(preview, asked),
        ),
        const SizedBox(height: AppSpacing.xs),
        TextButton(
          onPressed: _busy ? null : _clearPreview,
          child: const Text('Don\'t send it'),
        ),
      ];
    } else if (asked) {
      body = <Widget>[
        Text('$who asked for a photo.', style: textTheme.titleLarge),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          hasCamera
              ? 'You take it yourself and see it before it\'s sent. It\'s fine to say no.'
              : 'This device has no camera Guardian can use. Open Guardian on your phone to answer, or say no.',
          style: quiet,
        ),
      ];
      final Widget take = GuardianButton(
        label: 'Take a photo',
        expanded: true,
        size: camera ? GuardianButtonSize.large : GuardianButtonSize.regular,
        icon: camera ? cameraIcon : const Icon(Icons.photo_camera_outlined, size: 20),
        isLoading: _busy,
        onPressed: _take,
      );
      final Widget decline = TextButton(
        onPressed: _busy ? null : () => _run(() => ref.read(photoRepositoryProvider).decline(_id)),
        child: const Text('Not now'),
      );
      // On a phone on its side, saying no must not end up under the docked
      // button below.
      final bool beside = MediaQuery.sizeOf(context).height < 480 &&
          MediaQuery.textScalerOf(context).scale(1) <= 1.5;
      actions = <Widget>[
        if (hasCamera && beside)
          Row(
            children: <Widget>[
              Expanded(child: take),
              const SizedBox(width: AppSpacing.md),
              decline,
            ],
          )
        else ...<Widget>[
          if (hasCamera) ...<Widget>[take, const SizedBox(height: AppSpacing.xxs)],
          decline,
        ],
      ];
    } else {
      final Widget remove = GuardianButton(
        label: 'Remove this photo',
        variant: camera ? GuardianButtonVariant.text : GuardianButtonVariant.tonal,
        expanded: true,
        onPressed: _busy || latest == null ? null : _remove,
      );
      body = <Widget>[
        if (latest != null) ...<Widget>[
          SharedPhotoView(
            photo: latest,
            label: 'The photo you sent',
            maxHeight: camera ? room : scope == PhotoScope.shared ? 140 : 200,
          ),
          const SizedBox(height: AppSpacing.sm),
          Semantics(
            liveRegion: _sent || latest.pending,
            child: Text(
              latest.pending
                  ? 'Sending your photo to $who. Not confirmed yet.'
                  : '$who can see the photo you took ${LocationText.age(latest.takenAt, now)}.',
              style: textTheme.bodyLarge,
            ),
          ),
        ] else if (camera)
          Text(
            !latestState.hasValue
                ? (latestState.hasError ? 'Couldn\'t load your last photo.' : 'Checking your last photo…')
                : hasCamera
                    ? 'You see each photo before it\'s sent. $who gets only the latest one, and you can '
                        'remove it.'
                    : 'This device has no camera Guardian can use. Open Guardian on your phone to send a photo.',
            style: quiet,
          ),
      ];
      actions = <Widget>[
        if (camera && hasCamera) ...<Widget>[
          GuardianButton(
            label: latest == null ? 'Take a photo' : 'Take a new photo',
            icon: cameraIcon,
            size: GuardianButtonSize.large,
            // Quieter once there is a photo, and next to someone who asked.
            variant: latest != null || widget.named
                ? GuardianButtonVariant.tonal
                : GuardianButtonVariant.filled,
            expanded: true,
            isLoading: _busy,
            onPressed: _take,
          ),
          if (latest != null) const SizedBox(height: AppSpacing.xs),
        ],
        if (latest != null) remove,
      ];
    }

    final List<Widget> problem = <Widget>[
      if (_problem != null) ...<Widget>[
        FamilyNotice(message: _problem!, isError: true),
        if (_cameraProblem == PhotoProblem.noPermission)
          TextButton(
            onPressed: () => ref.read(deviceLocationSourceProvider).openAppSettings(),
            child: const Text('Open settings'),
          ),
      ],
    ];

    final Widget? pageHeader = widget.pageHeader;
    if (pageHeader != null) {
      return Theme(
        data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
        child: CameraLayout(
          content: <Widget>[
            pageHeader,
            SuccessPulse(
              trigger: _sent,
              borderRadius: AppBorderRadius.card,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: body),
            ),
          ],
          // Next to the button that was pressed.
          actions: <Widget>[
            ...problem,
            if (problem.isNotEmpty) const SizedBox(height: AppSpacing.sm),
            ...actions,
          ],
        ),
      );
    }

    final Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ...body,
        if (body.isNotEmpty && actions.isNotEmpty) const SizedBox(height: AppSpacing.md),
        ...actions,
        if (problem.isNotEmpty) const SizedBox(height: AppSpacing.sm),
        ...problem,
      ],
    );

    return Theme(
      data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
      child: Padding(
        padding: EdgeInsets.only(bottom: scope == PhotoScope.request ? AppSpacing.md : AppSpacing.xl),
        child: scope == PhotoScope.request
            // The same card grows from the question to the photo to "sent".
            ? SuccessPulse(
                trigger: _sent,
                borderRadius: AppBorderRadius.card,
                child: GuardianCard(child: content),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // A request already says who it is from.
                  if (camera ? widget.named && !asked : true) ...<Widget>[
                    SectionHeader(title: camera ? who : (widget.named ? 'Photo for $who' : 'Photo')),
                    const SizedBox(height: AppSpacing.sm),
                  ],
                  SuccessPulse(trigger: _sent, borderRadius: AppBorderRadius.card, child: content),
                ],
              ),
      ),
    );
  }
}
