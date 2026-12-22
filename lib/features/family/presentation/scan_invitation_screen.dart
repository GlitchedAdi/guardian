import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../location/providers/location_providers.dart';
import '../services/code_scanner.dart';
import '../services/invitation_qr.dart';
import 'invitation_redeem.dart';
import 'join_invitation_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Scan an invitation code (the person being invited). A scan only fills in
// the code: it goes through the same redeem as typing and then to the review
// screen, where they see who invited them and decide. One code is handled
// once, however long it stays in view; anything that isn't a Guardian code is
// ignored, and what it says is never shown or opened.
// ─────────────────────────────────────────────────────────────────────────────
class ScanInvitationScreen extends ConsumerStatefulWidget {
  const ScanInvitationScreen({super.key});

  static const String foreignCodeMessage =
      'That isn\'t a Guardian code. On their phone: Add family, then Show my code.';

  @override
  ConsumerState<ScanInvitationScreen> createState() => _ScanInvitationScreenState();
}

class _ScanInvitationScreenState extends ConsumerState<ScanInvitationScreen>
    with WidgetsBindingObserver {
  CodeScannerSession? _session;
  StreamSubscription<String>? _codes;

  bool _found = false;
  bool _foreign = false;
  RedeemOutcome? _problem;

  /// They went to change the permission, so ask again when they're back. Not
  /// otherwise: closing the system's own question resumes the app too, and
  /// would ask it twice.
  bool _wentToSettings = false;

  @override
  void initState() {
    super.initState();
    final CodeScanner scanner = ref.read(codeScannerProvider);
    if (!scanner.isSupported) return;
    WidgetsBinding.instance.addObserver(this);
    final CodeScannerSession session = _session = scanner.open();
    _codes = session.codes.listen(_onCode);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _codes?.cancel();
    _session?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final CodeScannerSession? session = _session;
    if (session == null) return;
    switch (state) {
      case AppLifecycleState.inactive:
        unawaited(session.stop());
      case AppLifecycleState.resumed:
        final bool denied = session.status.value == CodeScannerStatus.denied;
        if (!_found && _problem == null && (!denied || _wentToSettings)) {
          unawaited(session.start());
        }
        _wentToSettings = false;
      case AppLifecycleState.detached || AppLifecycleState.hidden || AppLifecycleState.paused:
        break;
    }
  }

  Future<void> _onCode(String text) async {
    if (_found || _problem != null || !mounted) return;
    final String? code = InvitationQr.decode(text);
    if (code == null) {
      if (!_foreign) setState(() => _foreign = true);
      return;
    }
    setState(() {
      _found = true;
      _foreign = false;
    });
    unawaited(_session!.freeze());
    final Duration pulse = AppMotion.of(context, AppMotion.pulse);
    // Checked while the pulse plays, so the pulse costs no waiting.
    final (RedeemOutcome outcome, _) =
        await (redeemInvitationCode(ref, code), Future<void>.delayed(pulse)).wait;
    if (!mounted) return;
    final String? id = outcome.relationshipId;
    if (id != null) {
      context.pushReplacementNamed('family-invitation', pathParameters: <String, String>{'id': id});
      return;
    }
    setState(() {
      _found = false;
      _problem = outcome;
    });
  }

  void _scanAgain() {
    setState(() {
      _problem = null;
      _foreign = false;
    });
    unawaited(_session!.start());
  }

  void _type() => context.pushReplacementNamed('family-join');

  @override
  Widget build(BuildContext context) {
    final CodeScannerSession? session = _session;
    // Nothing to scan with: only typing.
    if (session == null) return const JoinInvitationScreen();

    return Theme(
      data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
      child: Scaffold(
        body: ValueListenableBuilder<CodeScannerStatus>(
          valueListenable: session.status,
          builder: (BuildContext context, CodeScannerStatus status, _) => LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) {
              final bool wide = box.maxWidth > box.maxHeight && box.maxWidth >= 560;
              final bool usable =
                  status == CodeScannerStatus.ready || status == CodeScannerStatus.starting;
              final Widget camera = _Camera(
                preview: session.buildPreview(),
                usable: usable,
                found: _found,
              );
              final Widget panel = _panel(status, session, wide);
              // One Flex either way: turning the phone keeps the camera running.
              return Flex(
                direction: wide ? Axis.horizontal : Axis.vertical,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Expanded(child: camera),
                  ConstrainedBox(
                    constraints: wide
                        ? BoxConstraints.tightFor(width: math.min(400, box.maxWidth * 0.48))
                        : BoxConstraints(
                            // While scanning, the camera gets at least half.
                            maxHeight: box.maxHeight * (usable && _problem == null ? 0.5 : 0.62),
                          ),
                    child: panel,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// What to do now. The same panel grows and changes; it is never replaced.
  Widget _panel(CodeScannerStatus status, CodeScannerSession session, bool wide) {
    final RedeemOutcome? problem = _problem;
    final (String title, String? body) = switch (status) {
      _ when _found => ('Got it', 'Checking who invited you…'),
      _ when problem != null => (
          problem.informational ? 'You know this one' : 'That didn\'t work',
          problem.message,
        ),
      CodeScannerStatus.denied => (
          'Guardian can\'t use the camera',
          'Allow it in Settings to scan. Guardian only looks for a code while this screen is open. '
              'No picture is kept.',
        ),
      CodeScannerStatus.unavailable => (
          'The camera isn\'t available',
          'Another app may be using it. Try again, or type the code.',
        ),
      _ when _foreign => ('Still looking', ScanInvitationScreen.foreignCodeMessage),
      // At large text the camera needs the room more.
      _ => (
          'Scan their code',
          MediaQuery.textScalerOf(context).scale(1) > 1.5
              ? null
              : 'On their phone: Add family, then Show my code.',
        ),
    };
    final Widget? main = switch (status) {
      _ when _found => null,
      _ when problem != null => GuardianButton(
          label: 'Scan again',
          variant: problem.existing == null ? GuardianButtonVariant.filled : GuardianButtonVariant.text,
          expanded: true,
          onPressed: _scanAgain,
        ),
      CodeScannerStatus.denied => GuardianButton(
          label: 'Open settings',
          size: GuardianButtonSize.large,
          expanded: true,
          onPressed: () {
            _wentToSettings = true;
            unawaited(ref.read(deviceLocationSourceProvider).openAppSettings());
          },
        ),
      CodeScannerStatus.unavailable => GuardianButton(
          label: 'Try again',
          size: GuardianButtonSize.large,
          expanded: true,
          onPressed: () => unawaited(session.start()),
        ),
      _ => null,
    };
    final TextTheme textTheme = context.textTheme;

    return Material(
      color: AppColors.surface,
      child: SafeArea(
        left: false,
        top: wide,
        child: _grow(SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.xl, AppSpacing.xl, AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Semantics(
                  liveRegion: true,
                  child: MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        // Leaves the camera room at very large text.
                        MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.4,
                          child: Text(title, style: textTheme.headlineMedium),
                        ),
                        if (body != null) ...<Widget>[
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            body,
                            style: textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                if (problem?.existing != null) ...<Widget>[
                  ExistingInvitationAction(existing: problem!.existing!),
                  const SizedBox(height: AppSpacing.xs),
                ],
                if (main != null) ...<Widget>[main, const SizedBox(height: AppSpacing.xs)],
                Row(
                  children: <Widget>[
                    Expanded(
                      child: GuardianButton(
                        label: 'Type the code',
                        variant: main == null ? GuardianButtonVariant.tonal : GuardianButtonVariant.text,
                        onPressed: _found ? null : _type,
                      ),
                    ),
                    if (main == null && !_found)
                      ValueListenableBuilder<bool?>(
                        valueListenable: session.torchOn,
                        builder: (_, bool? on, _) => on == null
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: const EdgeInsets.only(left: AppSpacing.sm),
                                child: _TorchButton(on: on, onPressed: session.toggleTorch),
                              ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Not with a zero duration: a RenderAnimatedSize can't be instant.
  Widget _grow(Widget panel) => AppMotion.reduced(context)
      ? panel
      : AnimatedSize(
          duration: AppMotion.standard,
          curve: AppMotion.change,
          alignment: Alignment.topCenter,
          child: panel,
        );
}

class _TorchButton extends StatelessWidget {
  const _TorchButton({required this.on, required this.onPressed});

  final bool on;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: on ? 'Turn torch off' : 'Turn torch on',
        isSelected: on,
        style: IconButton.styleFrom(
          minimumSize: const Size(56, 56),
          backgroundColor: on ? AppColors.textPrimary : AppColors.surfaceContainerHigh,
          foregroundColor: on ? AppColors.background : AppColors.textPrimary,
          shape: const RoundedRectangleBorder(borderRadius: AppBorderRadius.control),
        ),
        onPressed: onPressed,
        icon: BlurSwitcher(
          stateKey: on,
          child: Icon(
            on ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded,
            size: 24,
          ),
        ),
      );
}

/// The camera, everything outside the frame dimmed so the frame is the focus.
class _Camera extends StatelessWidget {
  const _Camera({
    required this.preview,
    required this.usable,
    required this.found,
  });

  final Widget preview;
  final bool usable;
  final bool found;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final double top = MediaQuery.paddingOf(context).top;
          final double side = math.max(
            96,
            math.min(320, math.min(box.maxWidth - AppSpacing.xxxl * 2, box.maxHeight - top - 88)),
          );
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[
              const ColoredBox(color: AppColors.background),
              // Kept in place while unusable: it is what asks for permission.
              Semantics(
                image: true,
                label: usable ? 'Camera view' : null,
                child: ExcludeSemantics(child: preview),
              ),
              if (usable)
                CustomPaint(painter: _DimOutside(side: side, offset: top / 2))
              else
                const ColoredBox(color: AppColors.background),
              Padding(
                padding: EdgeInsets.only(top: top),
                child: Center(
                  child: usable
                      // Also the haptic tap: the phone answers in the hand.
                      ? SuccessPulse(
                          trigger: found,
                          color: AppColors.primary,
                          borderRadius: AppBorderRadius.sheet,
                          child: _Frame(side: side, found: found),
                        )
                      : const ExcludeSemantics(
                          child: Icon(
                            Icons.no_photography_outlined,
                            size: 56,
                            color: AppColors.textSecondary,
                          ),
                        ),
                ),
              ),
              Positioned(
                left: AppSpacing.xs,
                top: top + AppSpacing.xs,
                child: BackButton(
                  color: AppColors.textPrimary,
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    backgroundColor: AppColors.background,
                    visualDensity: VisualDensity.standard,
                  ),
                ),
              ),
            ],
          );
        },
      );
}

class _Frame extends StatelessWidget {
  const _Frame({required this.side, required this.found});

  final double side;
  final bool found;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.micro),
        width: side,
        height: side,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: AppBorderRadius.sheet,
          color: found ? AppColors.primary : AppColors.primary.withValues(alpha: 0),
          border: Border.all(color: found ? AppColors.primary : AppColors.textPrimary, width: 4),
        ),
        child: ExcludeSemantics(
          child: BlurSwitcher(
            stateKey: found,
            child: found
                ? Icon(
                    Icons.check_rounded,
                    size: side * 0.4,
                    color: AppColors.onPrimary,
                  )
                : const SizedBox.shrink(),
          ),
        ),
      );
}

class _DimOutside extends CustomPainter {
  const _DimOutside({required this.side, required this.offset});

  final double side;
  final double offset;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect frame = Rect.fromCenter(
      center: size.center(Offset(0, offset)),
      width: side,
      height: side,
    );
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRRect(AppBorderRadius.sheet.toRRect(frame)),
      Paint()..color = AppColors.scrim.withValues(alpha: 0.64),
    );
  }

  @override
  bool shouldRepaint(_DimOutside old) => old.side != side || old.offset != offset;
}
