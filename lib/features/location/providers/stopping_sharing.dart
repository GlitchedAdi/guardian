import 'package:flutter_riverpod/flutter_riverpod.dart';

enum Shared { location, battery, guardianLocation }

/// What this person removed but the server hasn't confirmed yet. This device
/// already shows it as gone, while the other person may still see it, so
/// every screen has to say so.
final stoppingSharingProvider =
    NotifierProvider<StoppingSharing, Set<(Shared, String)>>(StoppingSharing.new);

class StoppingSharing extends Notifier<Set<(Shared, String)>> {
  @override
  Set<(Shared, String)> build() => const <(Shared, String)>{};

  void start(Shared what, String relationshipId) =>
      state = <(Shared, String)>{...state, (what, relationshipId)};

  void done(Shared what, String relationshipId) {
    if (ref.mounted) state = state.difference(<(Shared, String)>{(what, relationshipId)});
  }
}
