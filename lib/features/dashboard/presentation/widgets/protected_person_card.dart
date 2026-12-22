import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../alerts/alerts.dart';
import '../../../alerts/presentation/incoming_alert_banner.dart';
import '../../../background_alerts/background_alerts.dart';
import '../../../battery/battery.dart';
import '../../../family/models/models.dart';
import '../../../location/models/location_models.dart';
import '../../../location/presentation/location_text.dart';
import '../../../location/presentation/open_in_maps_button.dart';
import '../../../location/presentation/person_map_preview.dart';
import '../../../location/providers/location_providers.dart';
import '../../../messaging/messaging.dart';
import '../halo_shell.dart';
import 'guardian_halo.dart';
import 'quiet_row.dart';

// ─────────────────────────────────────────────────────────────────────────────
// ProtectedPersonCard — Guardian Home, one person.
// Who, how old what we know is, their battery. Opening the card grows it for
// what to do next. Nothing is made up: a value that isn't shared is said in words,
// every location carries its age or when they paused, every battery level its age, and "Needs help" shows
// only while an alert from them is unanswered. Nothing measures whether
// someone is safe, so nothing says so.
// Who comes from the relationship itself (their own name, or what they are to
// the guardian); their profile is never read and their email never shown.
// ─────────────────────────────────────────────────────────────────────────────
class ProtectedPersonCard extends ConsumerWidget {
  const ProtectedPersonCard({
    super.key,
    required this.relationship,
    required this.expanded,
    required this.onToggle,
    this.alone = false,
  });

  final GuardianRelationship relationship;
  final bool expanded;
  final ValueChanged<bool> onToggle;

  /// The only person on the page: they get the map, a larger name, and
  /// Message in reach without opening anything.
  final bool alone;

  static const String sharingOffMessage = 'They aren\'t sharing their location or battery.';
  static const String locationOffMessage = 'Location sharing is off.';
  static const String waitingForLocationMessage =
      'Location sharing is on. Waiting for the first location.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TextTheme textTheme = context.textTheme;
    final String id = relationship.id;
    final String me = relationship.guardianUid;
    final String who = relationship.otherPerson(me);
    final String? name = relationship.otherPersonName(me);
    final DateTime now = ref.watch(locationClockProvider)();
    final AsyncValue<ProtectedPersonLocationShare?> share =
        ref.watch(protectedPersonShareProvider(id));
    final SharedLocation? place = share.value?.latest;
    final AsyncValue<BatteryShare?> batteryShare = ref.watch(batteryShareProvider(id));
    final BatteryReading? battery = batteryShare.value?.latest;
    final int unread = ref.watch(unreadMessagesProvider(id));
    final FamilyAlert? help = ref
        .watch(incomingAlertsProvider)
        .where((IncomingAlert i) => i.connection.id == id)
        .firstOrNull
        ?.alert;
    final FamilyAlert? lastAlert = ref.watch(alertsProvider(id)).value?.firstOrNull;
    final bool unseen = lastAlert != null &&
        lastAlert.senderUid == me &&
        lastAlert.createdAt != null &&
        lastAlert.acknowledgedAt == null &&
        now.difference(lastAlert.createdAt!) < const Duration(days: 1);

    // A phone on its side: who and Message fit next to the map, above the
    // docked button.
    final Size screen = MediaQuery.sizeOf(context);
    final bool beside = alone && screen.height < 480 && screen.width >= 560;
    final bool largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    final TextStyle? line = textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary);
    final Widget title = alone
        // Already large: growing it further only breaks names mid-word.
        ? MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.4,
            child: Text(who, style: textTheme.headlineLarge),
          )
        : Text(who, style: textTheme.titleLarge);
    final Widget avatar = PersonAvatar(name: name, size: largeText ? PersonAvatar.small : 56);
    // With several people and large text, only the name shares its line with
    // the avatar: the rest needs the whole width.
    final bool stacked = !alone && largeText;
    final Widget facts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (stacked)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[avatar, const SizedBox(width: AppSpacing.sm), Expanded(child: title)],
          )
        else
          title,
        const SizedBox(height: AppSpacing.xxs),
        if (alone)
          Text(
            _placeLine(share, batteryShare, now),
            style: place != null && place.isOld(now) ? line?.copyWith(color: AppColors.caution) : line,
          )
        else
          _Fact(
            icon: Icons.place_outlined,
            text: _shortPlaceLine(share, now),
            label: _placeLine(share, batteryShare, now),
            caution: place != null && place.isOld(now),
          ),
        if (battery != null) _BatteryLine(reading: battery, now: now, short: !alone),
        // Alone, the button right below says it.
        if (unread > 0 && !alone)
          Text(
            unread == 1 ? '1 new message' : '$unread new messages',
            style: textTheme.titleSmall?.copyWith(color: AppColors.primary),
          ),
        if (unseen)
          Text(
            'Hasn\'t seen your alert yet.',
            style: textTheme.titleSmall?.copyWith(color: AppColors.caution),
          ),
      ],
    );

    final Widget message = GuardianButton(
      label: unread == 0 ? 'Message' : 'Message ($unread new)',
      icon: const Icon(Icons.chat_bubble_rounded),
      size: beside ? GuardianButtonSize.regular : GuardianButtonSize.large,
      // Their alert is the brightest thing here until it is answered.
      variant: help == null ? GuardianButtonVariant.filled : GuardianButtonVariant.tonal,
      expanded: true,
      onPressed: () => context.pushNamed('conversation', pathParameters: <String, String>{'id': id}),
    );

    final List<String> details = _details(who, place, batteryShare, lastAlert, now);
    final Widget card = ExpandableCard(
      expanded: expanded,
      onToggle: onToggle,
      chevronAlignment: CrossAxisAlignment.start,
      header: alone || stacked
          ? facts
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                avatar,
                const SizedBox(width: AppSpacing.md),
                Expanded(child: facts),
              ],
            ),
      footer: alone ? message : null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (!alone && place != null) ...<Widget>[
            // The shared map may be off the screen by now.
            PersonMapPreview(relationshipId: id, name: who, height: 160),
            const SizedBox(height: AppSpacing.md),
          ],
          for (final String detail in details)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(detail, style: textTheme.bodyLarge),
            ),
          if (!alone) ...<Widget>[message, const SizedBox(height: AppSpacing.xs)],
          if (place != null)
            QuietRow(
              icon: Icons.map_outlined,
              title: 'Open in Maps',
              inset: 0,
              onTap: () => _openInMaps(context, ref, place),
            ),
          QuietRow(
            icon: Icons.photo_camera_outlined,
            title: 'Ask for a photo',
            inset: 0,
            onTap: () => HaloShell.of(context).goTo(HaloItem.camera),
          ),
          // The Alert page starts with everyone chosen, so it is offered here
          // only when that is this person.
          if (alone)
            QuietRow(
              icon: Icons.campaign_outlined,
              title: 'Send alert',
              inset: 0,
              onTap: () => HaloShell.of(context).goTo(HaloItem.alert),
            ),
          QuietRow(
            icon: Icons.tune_rounded,
            title: 'Manage connection',
            inset: 0,
            onTap: () => context.pushNamed('connection', pathParameters: <String, String>{'id': id}),
          ),
        ],
      ),
    );

    if (help == null && !alone) return card;
    // Setting up alerts and asking for help take room, but not the main action.
    final bool offered = ref.watch(backgroundAlertsProvider).value?.offerOnHome ?? false;
    final Widget? picture = !alone
        ? null
        : place != null
            ? PersonMapPreview(
                relationshipId: id,
                name: who,
                height: beside
                    ? 200
                    : math.max(110, mapHeight(context) * (offered ? 0.85 : 1) * (help != null ? 0.7 : 1)),
              )
            : Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, 0),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: PersonAvatar(
                    name: name,
                    size: largeText ? PersonAvatar.medium : PersonAvatar.hero,
                  ),
                ),
              );
    // One card: the help band and the map sit in its top edge.
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: AppBorderRadius.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (help != null) _NeedsHelp(alert: help, now: now),
          if (beside)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[Expanded(child: card), Expanded(child: picture!)],
            )
          else ...<Widget>[?picture, card],
        ],
      ),
    );
  }

  /// Large enough to lead the page, small enough to keep the person and the
  /// main action on screen with it.
  static double mapHeight(BuildContext context) {
    final double text = MediaQuery.textScalerOf(context).scale(1);
    return (MediaQuery.sizeOf(context).height * (text > 1.5 ? 0.25 : 0.36)).clamp(120.0, 340.0);
  }

  static Future<void> _openInMaps(BuildContext context, WidgetRef ref, SharedLocation place) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    bool opened = false;
    try {
      opened = await ref.read(linkOpenerProvider)(mapsUri(place));
    } catch (_) {
      // Said below, like a refused launch.
    }
    if (!opened) {
      messenger.showSnackBar(const SnackBar(content: Text('Couldn\'t open Maps on this device.')));
    }
  }

  static String _placeLine(
    AsyncValue<ProtectedPersonLocationShare?> share,
    AsyncValue<BatteryShare?> battery,
    DateTime now,
  ) {
    final SharedLocation? place = share.value?.latest;
    if (place != null) return LocationText.lastLocation(place, now);
    return switch (share) {
      AsyncData(value: null) =>
        battery.hasValue && battery.value == null ? sharingOffMessage : locationOffMessage,
      AsyncData(:final value) => LocationText.pausedWithout(value, now) ?? waitingForLocationMessage,
      AsyncError() => 'Couldn\'t load their location.',
      _ => 'Checking location…',
    };
  }

  /// The same for a narrow card, next to a pin and worded like the map's.
  static String _shortPlaceLine(AsyncValue<ProtectedPersonLocationShare?> share, DateTime now) {
    final SharedLocation? place = share.value?.latest;
    if (place != null) {
      // Both times matter once they paused.
      if (place.pausedAt != null) return LocationText.lastLocation(place, now);
      final String age = LocationText.age(place.recordedAt, now);
      return place.isStale(now) ? 'Outdated, $age' : age;
    }
    return switch (share) {
      AsyncData(value: null) => 'Location not shared',
      AsyncData(:final value) => LocationText.pausedWithout(value, now) ?? 'No location yet',
      AsyncError() => 'Couldn\'t load location',
      _ => 'Checking location…',
    };
  }

  /// What the closed card leaves out, as sentences.
  List<String> _details(
    String who,
    SharedLocation? place,
    AsyncValue<BatteryShare?> battery,
    FamilyAlert? alert,
    DateTime now,
  ) {
    final BatteryReading? reading = battery.value?.latest;
    return <String>[
      // Only when it's large enough to mislead: the map draws it anyway.
      if (place != null && (place.accuracyMeters ?? 0) > 100) ?LocationText.accuracy(place),
      if (reading == null && battery.hasError)
        'Couldn\'t load their battery level.'
      else if (reading == null && battery.value != null)
        'Waiting for the first battery level.'
      else if (reading == null && battery.hasValue && place != null)
        'They aren\'t sharing their battery level.',
      if (alert?.createdAt != null) _alertSentence(who, alert!, now),
    ];
  }

  String _alertSentence(String who, FamilyAlert a, DateTime now) {
    final String when = LocationText.age(a.createdAt!, now);
    final DateTime? seen = a.acknowledgedAt;
    return a.senderUid == relationship.guardianUid
        ? 'You sent the alert “${a.message}” $when. '
            '${seen == null ? 'Not seen yet.' : 'They saw it ${LocationText.age(seen, now)}.'}'
        : '$who sent the alert “${a.message}” $when. '
            '${seen == null ? 'You haven\'t answered it.' : 'You saw it.'}';
  }
}

/// "64%, charging, 4 minutes ago". In a [short] line the icon says charging.
class _BatteryLine extends StatelessWidget {
  const _BatteryLine({required this.reading, required this.now, required this.short});

  final BatteryReading reading;
  final DateTime now;
  final bool short;

  @override
  Widget build(BuildContext context) {
    final bool low = reading.level <= 20 && !reading.charging;
    // An old reading can't say what the charger is doing now.
    final bool charging = reading.charging && !reading.isStale(now);
    final String age = LocationText.age(reading.recordedAt, now);
    final String full = '${reading.level}%, ${charging ? 'charging, ' : ''}$age';
    return _Fact(
      icon: low
          ? Icons.battery_alert_rounded
          : charging
              ? Icons.battery_charging_full_rounded
              : Icons.battery_std_rounded,
      text: short ? '${reading.level}%, $age' : full,
      label: 'Battery $full',
      caution: low,
    );
  }
}

/// A small icon and what it says, read out as [label].
class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text, required this.label, required this.caution});

  final IconData icon;
  final String text;
  final String label;
  final bool caution;

  @override
  Widget build(BuildContext context) {
    final Color color = caution ? AppColors.caution : AppColors.textSecondary;
    final TextStyle style = context.textTheme.bodyLarge!.copyWith(
      color: color,
      fontFeatures: AppTypography.tabularFigures,
    );
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            // Beside the first line, however many there are.
            height: MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!,
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: AppSpacing.xxs),
          Flexible(child: Text(text, style: style)),
        ],
      ),
    );
  }
}

/// An alert from them that hasn't been answered. Pressing it brings the alert
/// back in front, with its place and the way to answer.
class _NeedsHelp extends StatelessWidget {
  const _NeedsHelp({required this.alert, required this.now});

  final FamilyAlert alert;
  final DateTime now;

  static const BorderRadius _shape =
      BorderRadius.vertical(top: Radius.circular(AppBorderRadius.radiusCard));

  /// Opens the strip that [WithIncomingAlerts] keeps at the top.
  static void _open(BuildContext context) {
    final Element? host =
        context.findAncestorStateOfType<State<WithIncomingAlerts>>()?.context as Element?;
    void visit(Element element) {
      if (element.widget case final IncomingAlertBanner banner) {
        if (banner.stage.value == 0) banner.onStage();
        return;
      }
      element.visitChildElements(visit);
    }

    host?.visitChildElements(visit);
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = context.textTheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: FocusRing(
          borderRadius: _shape,
          child: Material(
            color: AppColors.emergency,
            borderRadius: _shape,
            child: InkWell(
              borderRadius: _shape,
              onTap: () => _open(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Needs help',
                            style: textTheme.titleLarge?.copyWith(color: AppColors.onEmergency),
                          ),
                          Text(
                            '“${alert.message}”, ${LocationText.age(alert.createdAt!, now)}',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyLarge?.copyWith(color: AppColors.onEmergency),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    const ExcludeSemantics(
                      child: Icon(Icons.chevron_right_rounded, size: 24, color: AppColors.onEmergency),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Loading placeholder with the shape of the page to come.
class ProtectedPersonCardSkeleton extends StatelessWidget {
  const ProtectedPersonCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Skeleton(
            width: double.infinity,
            height: ProtectedPersonCard.mapHeight(context),
            borderRadius: AppBorderRadius.card,
          ),
          const SizedBox(height: AppSpacing.lg),
          const Skeleton(width: 180, height: 34),
          const SizedBox(height: AppSpacing.sm),
          const Skeleton(width: 220, height: 18),
        ],
      ),
    );
  }
}
