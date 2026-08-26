import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RecentActivity — Locked design for Guardian Home Screen.
// Minimal timeline with exactly three events:
// 1. Arrived Home
// 2. Started Charging
// 3. Location Updated
// ─────────────────────────────────────────────────────────────────────────────
class RecentActivity extends StatelessWidget {
  const RecentActivity({super.key});

  static const List<_ActivityItemData> _items = [
    _ActivityItemData(
      title: 'Arrived Home',
      time: '5 min ago',
      icon: Icons.home_rounded,
      color: Color(0xFF4ADE80),
    ),
    _ActivityItemData(
      title: 'Started Charging',
      time: '12 min ago',
      icon: Icons.battery_charging_full_rounded,
      color: Color(0xFFFBBF24),
    ),
    _ActivityItemData(
      title: 'Location Updated',
      time: '29 min ago',
      icon: Icons.my_location_rounded,
      color: AppColors.primary,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final colors = context.colors;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'RECENT ACTIVITY',
              style: textTheme.labelSmall?.copyWith(
                color: AppColors.outline,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.4,
              ),
            ),
            Text(
              'View All',
              style: textTheme.labelSmall?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),

        // Timeline list (exactly 3 items)
        Column(
          children: List.generate(_items.length, (index) {
            final item = _items[index];
            final isLast = index == _items.length - 1;

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Row(
                    children: [
                      // Status Dot / Icon
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: item.color.withValues(alpha: 0.12),
                        ),
                        child: Icon(
                          item.icon,
                          size: 16,
                          color: item.color,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),

                      // Event Title
                      Expanded(
                        child: Text(
                          item.title,
                          style: textTheme.bodyMedium?.copyWith(
                            color: colors.onSurface,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),

                      // Time
                      Text(
                        item.time,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.outline,
                        ),
                      ),

                      const SizedBox(width: AppSpacing.xs),

                      // Chevron
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: AppColors.outline.withValues(alpha: 0.5),
                      ),
                    ],
                  ),
                ),
                if (!isLast)
                  Padding(
                    padding: const EdgeInsets.only(left: 48),
                    child: Divider(
                      height: 1,
                      thickness: 1,
                      color: AppColors.outline.withValues(alpha: 0.08),
                    ),
                  ),
              ],
            );
          }),
        ),
      ],
    );
  }
}

class _ActivityItemData {
  const _ActivityItemData({
    required this.title,
    required this.time,
    required this.icon,
    required this.color,
  });

  final String title;
  final String time;
  final IconData icon;
  final Color color;
}
