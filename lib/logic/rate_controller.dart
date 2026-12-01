import 'package:flutter/foundation.dart';

import '../data/rate_repository.dart';

/// Holds the current rates for the UI. Never blocks: starts from the cache
/// (or bundled default) and refreshes in the background.
///
/// One fetch (base CAD, every supported currency) covers every pair, so
/// switching currencies never fetches. The automatic fetch (launch, resume)
/// runs only when the rates are from an earlier local day; a failure keeps
/// what we have and waits for the next launch or resume.
class RateController extends ChangeNotifier {
  RateController(this.repository) : _snapshot = repository.bundled;

  final RateRepository repository;
  RateSnapshot _snapshot;
  bool _busy = false;

  RateSnapshot get snapshot => _snapshot;

  /// Show the cached rate at once, then refresh if it is from an earlier day.
  Future<void> start() async {
    _set(await repository.loadInitial());
    await refresh();
  }

  /// Fetches when the rates are from an earlier day (launch, app resume), or
  /// always with [force] (pull-to-refresh).
  Future<void> refresh({bool force = false}) async {
    if (_busy || (!force && !repository.isFromEarlierDay(_snapshot))) return;
    _busy = true;
    try {
      _set(await repository.refresh(_snapshot));
    } finally {
      _busy = false;
    }
  }

  void _set(RateSnapshot s) {
    _snapshot = s;
    notifyListeners();
  }
}
