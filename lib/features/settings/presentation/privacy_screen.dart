import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../background_alerts/presentation/background_alerts_setup.dart';
import '../../family/presentation/family_page.dart';

/// What Guardian stores, who can see it, and for how long. Every statement
/// here is enforced by firestore.rules; change them together.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const List<(String, String)> sections = <(String, String)>[
    (
      'Who can see what',
      'Only the two people in a connection can see what is shared through it, and only while they '
          'are connected. Your profile is never shown to other people: they see the name you share '
          'with that connection, and a guardian\'s email address. The people who run Guardian can '
          'see account names and email addresses, and could access stored data to operate the service.',
    ),
    (
      'Location',
      'Off until you turn it on. It\'s sent about every 15 minutes while Guardian is open, never in '
          'the background. Only the latest location is kept. Turning it off pauses it: your guardian '
          'keeps your last location and sees when you paused, until you remove it in Sharing. A guardian '
          'can share their own location in the same way, but you aren\'t told how old it is or when they '
          'stop, so it may not be where they are now.',
    ),
    (
      'Maps',
      'Maps come from OpenStreetMap. When you look at a map, your device asks OpenStreetMap for '
          'pictures of that area, so it can tell roughly which area is being viewed, but Guardian '
          'doesn\'t send it any names or say whose location it is. Map pictures may stay on this '
          'device for a while so they don\'t have to be downloaded again.',
    ),
    (
      'Battery',
      'Off until you turn it on. Only the latest level is kept, and turning it off deletes it.',
    ),
    (
      'Camera',
      'Used only when you open it, to take a photo or to scan an invitation code. Scanning happens '
          'on this device: nothing the camera sees is stored or sent.',
    ),
    (
      'Photos',
      'A guardian can ask for a photo, but only the protected person can take and send one. Location '
          'and camera details are removed from the file first. Only the latest photo is kept, and they can remove '
          'it at any time.',
    ),
    (
      'Messages and alerts',
      'These can\'t be edited or deleted. They aren\'t end-to-end encrypted. When a connection ends, '
          'neither person can read them any more, but they stay stored, including a location you added '
          'to an alert.',
    ),
    (
      'Alerts while Guardian is closed',
      'On Android, you can let Guardian keep listening after you close it. It then stays connected to '
          'the same data you see in the app, checks only for new messages, alerts and photo requests, '
          'and never reads your location. An alert can appear over other apps and on the lock screen, '
          'with its text. Other notifications say who, not what. It stops when you turn it off or log '
          'out. $backgroundAlertsLimits',
    ),
    (
      'Ending a connection',
      'Either person can end it at any time. Location, battery and photos are deleted at that moment.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return FamilyPage(
      title: 'Privacy',
      children: <Widget>[
        for (final (int i, (String title, String body)) in sections.indexed) ...<Widget>[
          if (i > 0) const SizedBox(height: AppSpacing.xl),
          SectionHeader(title: title),
          const SizedBox(height: AppSpacing.xs),
          Text(body, style: context.textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary)),
        ],
      ],
    );
  }
}
