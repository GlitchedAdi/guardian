import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../widgets/dashboard_page_frame.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AlertPage — Broadcast emergency message.
// Alert sending is not connected yet. The screen says so plainly, keeps the
// composer and Send alert button in place for the future feature, and leaves
// them disabled so nothing pretends to work. Red is reserved for the send
// action only.
// ─────────────────────────────────────────────────────────────────────────────
class AlertPage extends StatelessWidget {
  const AlertPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const DashboardPageFrame(
      child: SingleChildScrollView(
        padding: DashboardLayout.scrollPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: 'Alert',
              subtitle: 'Broadcast an emergency message',
            ),
            SizedBox(height: AppSpacing.xl),
            InlineNotice(
              icon: Icons.warning_amber_rounded,
              iconColor: AppColors.caution,
              message:
                  'Alert sending isn\'t connected yet. In an emergency, contact '
                  'your local emergency services directly.',
            ),
            SizedBox(height: AppSpacing.xl),

            // ── Message ──────────────────────────────────────────────────
            GuardianTextField(
              labelText: 'Message',
              hintText: 'Type your emergency message…',
              maxLines: 4,
              minLines: 3,
              enabled: false,
            ),
            SizedBox(height: AppSpacing.xxl),

            // ── Recipients ───────────────────────────────────────────────
            SectionHeader(title: 'Recipients'),
            SizedBox(height: AppSpacing.sm),
            EmptyState(
              compact: true,
              icon: Icons.group_outlined,
              title: 'No recipients yet',
              message:
                  'The people who receive your alert will be listed here when '
                  'alert sending is connected.',
            ),
            SizedBox(height: AppSpacing.xxl),

            // ── Send ─────────────────────────────────────────────────────
            GuardianButton(
              label: 'Send alert',
              icon: Icon(Icons.campaign_rounded, size: 22),
              variant: GuardianButtonVariant.emergency,
              expanded: true,
            ),
          ],
        ),
      ),
    );
  }
}
