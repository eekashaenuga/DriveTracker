import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../features/care/presentation/care_screen.dart';
import '../features/daily_records/presentation/history_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/insights/presentation/insights_screen.dart';
import '../features/quick_add/presentation/add_record_sheet.dart';
import 'app_controller.dart';
import 'shell/shell_controller.dart';

/// Home · History · Care · Insights, each with its own navigator so a tab
/// keeps its stack and scroll position while another tab is showing.
///
/// Forms, record details and Vehicles & data are pushed on the root navigator
/// (see `AppNavigation`), so they cover the bar as in the designs. Pages a tab
/// opens for itself (for example an Insights detail) stay inside the tab.
class DriveTrackerShell extends StatefulWidget {
  const DriveTrackerShell({super.key});

  @override
  State<DriveTrackerShell> createState() => _DriveTrackerShellState();
}

class _DriveTrackerShellState extends State<DriveTrackerShell> {
  final Map<ShellTab, GlobalKey<NavigatorState>> _navigatorKeys = {
    for (final tab in ShellTab.values)
      tab: GlobalKey<NavigatorState>(debugLabel: 'tab_${tab.name}'),
  };
  final Map<ShellTab, HeroController> _heroControllers = {
    for (final tab in ShellTab.values)
      tab: MaterialApp.createMaterialHeroController(),
  };
  late final Map<ShellTab, _TabObserver> _observers = {
    for (final tab in ShellTab.values) tab: _TabObserver(_stackChanged),
  };
  final Set<ShellTab> _visited = {ShellTab.home};
  final Set<ShellTab> _deeperThanRoot = {};
  int? _seenHomeRequests;
  int? _seenResetRequests;

  @override
  void dispose() {
    for (final controller in _heroControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _stackChanged() {
    final deeper = {
      for (final tab in ShellTab.values)
        if (_navigatorKeys[tab]!.currentState?.canPop() ?? false) tab,
    };
    if (setEquals(deeper, _deeperThanRoot)) return;
    // Observers fire during navigation; rebuild after the frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {
        _deeperThanRoot
          ..clear()
          ..addAll(deeper);
      });
    });
  }

  void _popAllTabsToRoot() {
    for (final key in _navigatorKeys.values) {
      key.currentState?.popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shell = context.watch<ShellController>();
    // After a restore or undo, navigation restarts at Home.
    final homeRequests = context.select<DriveTrackerController, int>(
      (controller) => controller.homeNavigationRequests,
    );
    if (_seenHomeRequests != null && homeRequests != _seenHomeRequests) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) shell.resetToHome();
      });
    }
    _seenHomeRequests = homeRequests;
    if (_seenResetRequests != null &&
        shell.resetRequests != _seenResetRequests) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _popAllTabsToRoot();
      });
    }
    _seenResetRequests = shell.resetRequests;

    final tab = shell.tab;
    _visited.add(tab);
    final showFab = tab == ShellTab.home || tab == ShellTab.history;
    final atHomeRoot =
        tab == ShellTab.home && !_deeperThanRoot.contains(ShellTab.home);

    return PopScope(
      canPop: atHomeRoot,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack(shell);
      },
      child: Scaffold(
        body: IndexedStack(
          index: tab.index,
          children: [
            for (final t in ShellTab.values)
              _visited.contains(t)
                  ? HeroControllerScope(
                      controller: _heroControllers[t]!,
                      child: Navigator(
                        key: _navigatorKeys[t],
                        observers: [_observers[t]!],
                        onGenerateRoute: (settings) => MaterialPageRoute<void>(
                          settings: settings,
                          builder: (_) => _rootFor(t),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
          ],
        ),
        floatingActionButton: showFab
            ? FloatingActionButton(
                key: const Key('mainActionButton'),
                tooltip: 'Add record',
                onPressed: () => showAddRecordSheet(context),
                child: const Icon(Icons.add_rounded, size: 28),
              )
            : null,
        bottomNavigationBar: NavigationBar(
          key: const Key('shellNavigationBar'),
          selectedIndex: tab.index,
          onDestinationSelected: (index) {
            final selected = ShellTab.values[index];
            if (selected == tab) {
              // Re-selecting a tab returns it to its root.
              _navigatorKeys[selected]!.currentState?.popUntil(
                (route) => route.isFirst,
              );
            }
            shell.selectTab(selected);
          },
          destinations: const [
            NavigationDestination(
              key: Key('navHome'),
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              key: Key('navHistory'),
              icon: Icon(Icons.format_list_bulleted_rounded),
              label: 'History',
            ),
            NavigationDestination(
              key: Key('navCare'),
              icon: Icon(Icons.shield_outlined),
              selectedIcon: Icon(Icons.shield_rounded),
              label: 'Care',
            ),
            NavigationDestination(
              key: Key('navInsights'),
              icon: Icon(Icons.bar_chart_rounded),
              label: 'Insights',
            ),
          ],
        ),
      ),
    );
  }

  /// Back: pop inside the tab first, then a non-Home tab goes to Home, and
  /// Home's root exits (handled by `canPop`).
  void _handleBack(ShellController shell) {
    final navigator = _navigatorKeys[shell.tab]!.currentState;
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
      return;
    }
    if (shell.tab != ShellTab.home) {
      shell.goHome();
      return;
    }
    SystemNavigator.pop();
  }

  Widget _rootFor(ShellTab tab) {
    return switch (tab) {
      ShellTab.home => const HomeScreen(),
      ShellTab.history => const HistoryScreen(),
      ShellTab.care => const CareScreen(),
      ShellTab.insights => const _ShellInsights(),
    };
  }
}

class _ShellInsights extends StatelessWidget {
  const _ShellInsights();

  @override
  Widget build(BuildContext context) {
    final request = context.select<ShellController, InsightsDetailRequest?>(
      (shell) => shell.insightsRequest,
    );
    return InsightsScreen(detailRequest: request);
  }
}

class _TabObserver extends NavigatorObserver {
  _TabObserver(this.onChanged);

  final VoidCallback onChanged;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged();

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChanged();

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      onChanged();
}
