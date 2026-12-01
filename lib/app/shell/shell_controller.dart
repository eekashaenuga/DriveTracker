import 'package:flutter/foundation.dart';

import '../../features/insights/presentation/insights_detail_screen.dart';

/// The four bottom-navigation destinations, in display order.
enum ShellTab { home, history, care, insights }

/// The segments of the Care tab, in display order.
enum CareSegment {
  due('Due'),
  documents('Documents'),
  maintenance('Maintenance');

  const CareSegment(this.label);
  final String label;
}

/// A one-shot request to open an Insights detail page (Costs, Fuel …).
@immutable
class InsightsDetailRequest {
  const InsightsDetailRequest(this.id, this.kind);
  final int id;
  final InsightDetailKind kind;
}

/// Which tab is showing and what the Care / Insights tabs were asked to show.
///
/// Lives above `MaterialApp` so notification routing can land inside the right
/// tab, and is read by Home for "See all", the stat cards and "History".
class ShellController extends ChangeNotifier {
  ShellTab _tab = ShellTab.home;
  CareSegment _careSegment = CareSegment.due;
  String? _careVehicleId;
  int _careRequest = 0;
  InsightsDetailRequest? _insightsRequest;
  int _insightsRequestIds = 0;
  int _resetRequests = 0;

  ShellTab get tab => _tab;
  CareSegment get careSegment => _careSegment;

  /// A vehicle the Care tab was explicitly scoped to (notification routing),
  /// or `null` to follow the selected vehicle.
  String? get careVehicleId => _careVehicleId;

  /// Bumped on every [openCare] so the hosted screens rebuild their scope.
  int get careRequest => _careRequest;
  InsightsDetailRequest? get insightsRequest => _insightsRequest;

  /// Bumped when every tab should return to its root (restore, undo).
  int get resetRequests => _resetRequests;

  void selectTab(ShellTab tab) {
    if (_tab == tab) return;
    _tab = tab;
    notifyListeners();
  }

  void selectCareSegment(CareSegment segment) {
    if (_careSegment == segment) return;
    _careSegment = segment;
    notifyListeners();
  }

  void openCare({CareSegment segment = CareSegment.due, String? vehicleId}) {
    _tab = ShellTab.care;
    _careSegment = segment;
    _careVehicleId = vehicleId;
    _careRequest += 1;
    notifyListeners();
  }

  void openInsights([InsightDetailKind? detail]) {
    _tab = ShellTab.insights;
    if (detail != null) {
      _insightsRequestIds += 1;
      _insightsRequest = InsightsDetailRequest(_insightsRequestIds, detail);
    }
    notifyListeners();
  }

  void openHistory() => selectTab(ShellTab.history);

  void goHome() => selectTab(ShellTab.home);

  /// Every tab back to its root and Home showing (after restore or undo).
  void resetToHome() {
    _tab = ShellTab.home;
    _careSegment = CareSegment.due;
    _careVehicleId = null;
    _careRequest += 1;
    _insightsRequest = null;
    _resetRequests += 1;
    notifyListeners();
  }
}
