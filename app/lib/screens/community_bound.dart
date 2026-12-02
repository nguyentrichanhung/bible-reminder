import 'package:material_ui/material_ui.dart';

import '../community/community_controller.dart';

/// A Community screen belongs to the account it was opened for. When that
/// account is lost or replaced, the screen and anything above it (a
/// confirmation, say) close, and nothing it still has on the way may land
/// (owner rule 2026-12-03).
mixin CommunityBound<T extends StatefulWidget> on State<T> {
  CommunityController get community;

  late final int _openedFor;
  bool _leaving = false;

  /// True once the screen is closing; queued work and late results stop here.
  bool get leaving => _leaving;

  /// True while the account that opened the screen is still the current one.
  bool get stillOwner => !_leaving && community.generation == _openedFor;

  @override
  void initState() {
    super.initState();
    // Read before the screen starts any request, so a change during the first
    // one is seen.
    _openedFor = community.generation;
    community.addListener(_checkOwner);
  }

  @override
  void dispose() {
    community.removeListener(_checkOwner);
    super.dispose();
  }

  void _checkOwner() {
    if (community.generation != _openedFor) leave();
  }

  /// Closes this screen and whatever sits above it, once.
  void leave() {
    if (_leaving || !mounted) return;
    _leaving = true;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    final navigator = Navigator.of(context);
    navigator.popUntil((page) => page == route);
    navigator.pop();
  }
}
