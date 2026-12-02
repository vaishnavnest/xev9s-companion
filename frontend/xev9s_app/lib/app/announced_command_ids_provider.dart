import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/app_constants.dart';

/// Tracks the most recent command IDs announced by [GlobalCommandResultListener]
/// so [GlobalNotificationListener] can suppress duplicate failure/timeout banners.
class AnnouncedCommandIdsNotifier extends Notifier<List<String>> {
  @override
  List<String> build() => const <String>[];

  void add(String commandId) {
    if (commandId.isEmpty || state.contains(commandId)) return;
    final next = <String>[...state, commandId];
    if (next.length > AppConstants.announcedCommandIdsMax) {
      state = List<String>.unmodifiable(
        next.sublist(next.length - AppConstants.announcedCommandIdsMax),
      );
    } else {
      state = List<String>.unmodifiable(next);
    }
  }

  void clear() {
    state = const <String>[];
  }
}

final announcedCommandIdsProvider =
    NotifierProvider<AnnouncedCommandIdsNotifier, List<String>>(
      AnnouncedCommandIdsNotifier.new,
    );
