import 'package:flutter/material.dart';

import '../widgets/guardian_header.dart';
import '../widgets/protected_person_card.dart';
import '../widgets/recent_activity.dart';
import '../../../../core/theme/theme.dart';

// ─────────────────────────────────────────────────────────────────────────────
// HomePage — Guardian Sprint 1 Locked Design.
// Layout:
// Guardian Header
// ↓
// PROTECTED PEOPLE
// ↓
// ProtectedPersonCard
// ↓
// RECENT ACTIVITY
// ↓
// Floating Guardian Button
// Nothing else.
// ─────────────────────────────────────────────────────────────────────────────
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Guardian Header
              const GuardianHeader(),
              const SizedBox(height: AppSpacing.xl),

              // 2. Protected People Section
              Text(
                'PROTECTED PEOPLE',
                style: textTheme.labelSmall?.copyWith(
                  color: AppColors.outline,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.4,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),

              // 3. ProtectedPersonCard
              const ProtectedPersonCard(),

              const SizedBox(height: AppSpacing.xxl),

              // 4. Recent Activity
              const RecentActivity(),

              // Padding at bottom for Floating Guardian Button (76dp + spacing)
              const SizedBox(height: 100),
            ],
          ),
        ),
      ),
    );
  }
}