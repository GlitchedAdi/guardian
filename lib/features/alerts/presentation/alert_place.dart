import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../location/models/location_models.dart';
import '../../location/presentation/family_map.dart';
import '../../location/presentation/location_text.dart';
import '../../location/presentation/open_in_maps_button.dart';
import '../../location/providers/location_providers.dart';
import '../alerts.dart';

/// Opens where someone was when they sent [alert]. Use it wherever an alert
/// with a place is mentioned, so the place isn't lost once it was answered.
class AlertPlaceButton extends StatelessWidget {
  const AlertPlaceButton({super.key, required this.alert, required this.from});

  final FamilyAlert alert;
  final String from;

  @override
  Widget build(BuildContext context) {
    if (alert.place == null) return const SizedBox.shrink();
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.standard,
        ),
        onPressed: () => Navigator.of(context).push(AlertPlaceScreen.route(alert, from)),
        icon: const Icon(Icons.place_outlined, size: 20),
        label: const Text('See where they were'),
      ),
    );
  }
}

/// The place sent with one alert, on the full map. It is where they were
/// then: a location they share since isn't mixed in.
class AlertPlaceScreen extends ConsumerWidget {
  const AlertPlaceScreen({super.key, required this.from, required this.message, required this.place});

  final String from;
  final String message;
  final SharedLocation place;

  static Route<void> route(FamilyAlert alert, String from) => MaterialPageRoute<void>(
        builder: (_) => AlertPlaceScreen(from: from, message: alert.message, place: alert.place!),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TextTheme textTheme = context.textTheme;
    final DateTime now = ref.watch(locationClockProvider)();
    final Widget map = FamilyMap(people: <MapPerson>[MapPerson(id: from, name: from, place: place)]);
    final Widget details = SingleChildScrollView(
      padding: AppSpacing.xl.allInsets,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(from, style: textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.xxs),
          Text('Sent with the alert “$message”.', style: textTheme.bodyLarge),
          Text(
            'They were here ${LocationText.age(place.recordedAt, now)}.',
            style: textTheme.bodyLarge?.copyWith(color: place.isStale(now) ? AppColors.caution : null),
          ),
          if (LocationText.accuracy(place) case final String accuracy)
            Text(accuracy, style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: AppSpacing.lg),
          OpenInMapsButton(place: place, prominent: true),
        ],
      ),
    );

    return Theme(
      data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(style: IconButton.styleFrom(minimumSize: const Size(48, 48))),
          title: const Text('Where they were'),
        ),
        body: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) =>
                box.maxWidth > box.maxHeight && box.maxWidth >= 560
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Expanded(child: map),
                          SizedBox(width: (box.maxWidth * 0.4).clamp(240, 380), child: details),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Expanded(child: map),
                          ConstrainedBox(
                            constraints: BoxConstraints(maxHeight: box.maxHeight * 0.5),
                            child: details,
                          ),
                        ],
                      ),
          ),
        ),
      ),
    );
  }
}
