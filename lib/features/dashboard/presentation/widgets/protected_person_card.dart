import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../location/models/location_models.dart';

/// Safety state of a protected person. Only pass a value that comes from real
/// data; null renders as "Status unknown".
enum SafetyStatus { safe, caution, needsHelp }

// ─────────────────────────────────────────────────────────────────────────────
// ProtectedPersonCard — Guardian Home.
// Hierarchy: Who? → Are they okay? → Since when? → Where? → Battery.
// Every value is optional and nothing is ever made up:
// • some values known → one row each, missing ones read "Not available yet";
// • none known → a single quiet sentence instead of three empty rows.
// The card is announced as one summary by screen readers.
// ─────────────────────────────────────────────────────────────────────────────
class ProtectedPersonCard extends StatelessWidget {
  const ProtectedPersonCard({
    super.key,
    required this.title,
    this.subtitle,
    this.name,
    this.status,
    this.locationLabel,
    this.lastUpdated,
    this.batteryLevel,
    this.unavailableMessage,
  });

  /// Who: the person's name, or their relationship when no name is known.
  final String title;

  /// Relationship detail, e.g. "Connected since Mar 2, 2026".
  final String? subtitle;

  /// Used only for the avatar initial.
  final String? name;

  final SafetyStatus? status;
  final String? locationLabel;
  final DateTime? lastUpdated;

  /// 0.0 to 1.0.
  final double? batteryLevel;

  /// Shown instead of [nothingSharedMessage] when the reason is known (e.g.
  /// "Location sharing is off").
  final String? unavailableMessage;

  /// Older than this, a location reads as "Last seen" in the caution colour:
  /// two missed sharing intervals (see LocationSharingPolicy).
  static const Duration staleAfter = LocationSharingPolicy.staleAfter;

  static const String _notAvailable = 'Not available yet';

  /// Shown when no live detail is known at all.
  static const String nothingSharedMessage =
      'Location, last update and battery aren\'t available yet.';

  /// When their location sharing is known to be off / on without a location.
  static const String sharingOffMessage =
      'Location sharing is off. Battery isn\'t available yet.';
  static const String waitingForLocationMessage =
      'Location sharing is on. Waiting for the first location. Battery isn\'t '
      'available yet.';

  bool get _hasAnyDetail =>
      locationLabel != null || lastUpdated != null || batteryLevel != null;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppBorderRadius.card,
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Who? ── then ── Are they okay? ──
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PersonAvatar(name: name),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Identity wraps in full at large text; never cut short.
                      Text(title, style: textTheme.titleLarge),
                      if (subtitle != null) ...[
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          subtitle!,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.sm),
                      _statusPill(),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            const Divider(),
            const SizedBox(height: AppSpacing.sm),

            // ── Since when? → Where? → Battery ──
            if (_hasAnyDetail) ...[
              _recencyRow(),
              DetailRow(
                icon: Icons.place_outlined,
                label: 'Location',
                value: locationLabel ?? _notAvailable,
                muted: locationLabel == null,
              ),
              _batteryRow(),
            ] else
              _NothingShared(message: unavailableMessage ?? nothingSharedMessage),
          ],
        ),
      ),
    );
  }

  Widget _statusPill() {
    return switch (status) {
      SafetyStatus.safe => const StatusPill(
          label: 'Safe',
          icon: Icons.verified_user_outlined,
          tone: StatusTone.safe,
        ),
      SafetyStatus.caution => const StatusPill(
          label: 'Check in',
          icon: Icons.error_outline_rounded,
          tone: StatusTone.caution,
        ),
      SafetyStatus.needsHelp => const StatusPill(
          label: 'Needs help',
          icon: Icons.sos_rounded,
          tone: StatusTone.emergency,
        ),
      null => const StatusPill(
          label: 'Status unknown',
          icon: Icons.help_outline_rounded,
        ),
    };
  }

  Widget _recencyRow() {
    final DateTime? updated = lastUpdated;
    if (updated == null) {
      return const DetailRow(
        icon: Icons.schedule_rounded,
        label: 'Last update',
        value: _notAvailable,
        muted: true,
      );
    }

    final Duration age = DateTime.now().difference(updated);
    final bool stale = age > staleAfter;
    return DetailRow(
      icon: Icons.schedule_rounded,
      label: stale ? 'Last seen' : 'Last update',
      value: _formatAge(age),
      valueColor: stale ? AppColors.caution : null,
    );
  }

  Widget _batteryRow() {
    final double? level = batteryLevel;
    if (level == null) {
      return const DetailRow(
        icon: Icons.battery_unknown_rounded,
        label: 'Battery',
        value: _notAvailable,
        muted: true,
      );
    }

    final int percent = (level.clamp(0.0, 1.0) * 100).round();
    final bool low = percent <= 20;
    return DetailRow(
      icon: low ? Icons.battery_alert_rounded : Icons.battery_std_rounded,
      label: 'Battery',
      value: '$percent%',
      valueColor: low ? AppColors.caution : null,
    );
  }

  static String _formatAge(Duration age) {
    if (age.inMinutes < 1) return 'Just now';
    if (age.inMinutes < 60) return '${age.inMinutes} min ago';
    if (age.inHours < 24) return '${age.inHours} h ago';
    return '${age.inDays} d ago';
  }
}

/// One quiet line in place of three "Not available yet" rows.
class _NothingShared extends StatelessWidget {
  const _NothingShared({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ExcludeSemantics(
            child: Icon(
              Icons.info_outline_rounded,
              size: 20,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: context.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Loading placeholder with the same shape as [ProtectedPersonCard].
class ProtectedPersonCardSkeleton extends StatelessWidget {
  const ProtectedPersonCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppBorderRadius.card,
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Skeleton(width: 48, height: 48, borderRadius: AppBorderRadius.pill),
                SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Skeleton(width: 140, height: 22),
                      SizedBox(height: AppSpacing.xs),
                      Skeleton(width: 170, height: 14),
                      SizedBox(height: AppSpacing.sm),
                      Skeleton(width: 120, height: 26, borderRadius: AppBorderRadius.pill),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: AppSpacing.lg),
            Skeleton(height: 16),
          ],
        ),
      ),
    );
  }
}
