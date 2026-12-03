/// Asking before the app takes the user away from a screen with unsaved
/// input (a tap on a bill's notification while an expense is being added).
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The screen on top with something unsaved puts its question here while it
/// is open, and takes it away when it closes.
class LeaveGuard {
  /// Asks the user if needed; true when leaving loses nothing, or the user
  /// chose to discard.
  Future<bool> Function()? ask;

  /// True when nothing stops leaving the screen on top now.
  Future<bool> mayLeave() async {
    final ask = this.ask;
    return ask == null || await ask();
  }
}

final leaveGuardProvider = Provider<LeaveGuard>((ref) => LeaveGuard());
