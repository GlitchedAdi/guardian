import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../models/location_models.dart';

/// Opens a web address outside the app (overridable in tests).
final linkOpenerProvider = Provider<Future<bool> Function(Uri)>((ref) {
  return (Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
});

Uri mapsUri(SharedLocation place) => Uri.https('www.google.com', '/maps/search/', <String, String>{
      'api': '1',
      'query': '${place.latitude},${place.longitude}',
    });

/// Shows a shared location in the device's maps app or browser. Coordinates
/// leave Guardian only when this is pressed.
class OpenInMapsButton extends ConsumerWidget {
  const OpenInMapsButton({super.key, required this.place, this.style, this.prominent = false});

  final SharedLocation place;
  final ButtonStyle? style;

  /// A large filled button, for where this is the main thing to do.
  final bool prominent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const Widget label = Text('Open in Maps');
    if (prominent) {
      return FocusRing(
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 56),
            textStyle: context.textTheme.labelLarge?.copyWith(fontSize: 16),
          ).merge(style),
          icon: const Icon(Icons.map_outlined, size: 20),
          label: label,
          onPressed: () => _open(context, ref),
        ),
      );
    }
    return TextButton.icon(
      style: style,
      icon: const Icon(Icons.map_outlined, size: 18),
      label: label,
      onPressed: () => _open(context, ref),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    bool opened = false;
    try {
      opened = await ref.read(linkOpenerProvider)(mapsUri(place));
    } catch (_) {
      // Reported below, like a refused launch.
    }
    if (!opened) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Couldn\'t open Maps on this device.')),
      );
    }
  }
}
