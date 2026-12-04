import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../branding/zentho_logo.dart';
import '../../data/repositories/finance_repository.dart';
import '../../theme/zentho_colors.dart';
import '../../widgets/responsive.dart';
import '../accounts/accounts_screen.dart';
import '../budgets/budgets_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../goals/goals_screen.dart';
import '../investments/investments_screen.dart';
import '../reports/reports_screen.dart';
import '../settings/settings_screen.dart';
import '../transactions/transactions_screen.dart';
import '../user/user_screen.dart';
import '../walkthrough/walkthrough_controller.dart';
import '../walkthrough/walkthrough_overlay.dart';
import '../walkthrough/walkthrough_steps.dart';

class _Dest {
  const _Dest(this.icon, this.selected, this.label, this.target);
  final IconData icon;
  final IconData selected;
  final String label;
  final WalkthroughTarget target;
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  var _tourSynced = false;

  static const _destinations = [
    _Dest(
      Icons.dashboard_outlined,
      Icons.dashboard,
      'Home',
      WalkthroughTarget.home,
    ),
    _Dest(
      Icons.swap_horiz_outlined,
      Icons.swap_horiz,
      'Activity',
      WalkthroughTarget.activity,
    ),
    _Dest(
      Icons.insights_outlined,
      Icons.insights,
      'Reports',
      WalkthroughTarget.reports,
    ),
    _Dest(
      Icons.pie_chart_outline,
      Icons.pie_chart,
      'Budgets',
      WalkthroughTarget.budgets,
    ),
    _Dest(Icons.flag_outlined, Icons.flag, 'Goals', WalkthroughTarget.goals),
    _Dest(
      Icons.show_chart_outlined,
      Icons.show_chart,
      'Invest',
      WalkthroughTarget.invest,
    ),
  ];

  late final List<Widget> _pages = const [
    DashboardScreen(),
    TransactionsScreen(),
    ReportsScreen(),
    BudgetsScreen(),
    GoalsScreen(),
    InvestmentsScreen(),
  ];

  final _navKeys = {
    for (final target in WalkthroughTarget.values) target: GlobalKey(),
  };
  final _addKey = GlobalKey();
  final _accountsKey = GlobalKey();
  final _userKey = GlobalKey();

  WalkthroughController? _tourOf(BuildContext context) {
    try {
      return Provider.of<WalkthroughController>(context);
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_tourSynced) return;
    final tour = _tourOf(context);
    if (tour == null) return;
    _tourSynced = true;
    final onboardingComplete = context
        .read<FinanceRepository>()
        .settings
        .onboardingComplete;
    unawaited(tour.sync(onboardingComplete: onboardingComplete));
  }

  @override
  Widget build(BuildContext context) {
    final bp = Responsive.of(context);
    final repo = context.watch<FinanceRepository>();
    final tour = _tourOf(context);
    final showingTour = tour?.visible ?? false;
    if (showingTour) {
      final wanted = tour!.current.shellIndex;
      if (wanted != null) _index = wanted;
    }

    final shell = AtmosphereBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          titleSpacing: 20,
          title: Row(
            children: [
              const ZenthoWordmark(compact: true),
              const Spacer(),
              if (bp != AppBreakpoint.phone) ...[
                TextButton(
                  key: _accountsKey,
                  onPressed: () => _openExtra(context, const AccountsScreen()),
                  child: const Text('Accounts'),
                ),
              ],
              IconButton(
                key: _userKey,
                tooltip: 'User',
                onPressed: () => _openExtra(context, const UserScreen()),
                icon: const Icon(Icons.person_outline),
              ),
              IconButton(
                tooltip: 'Settings',
                onPressed: () => _openExtra(context, const SettingsScreen()),
                icon: const Icon(Icons.tune),
              ),
            ],
          ),
        ),
        body: Row(
          children: [
            if (bp == AppBreakpoint.desktop)
              NavigationRail(
                selectedIndex: _index,
                onDestinationSelected: showingTour
                    ? null
                    : (i) => setState(() => _index = i),
                labelType: NavigationRailLabelType.all,
                backgroundColor: Colors.white.withValues(alpha: 0.55),
                destinations: [
                  for (final d in _destinations)
                    NavigationRailDestination(
                      icon: Icon(d.icon, key: _navKeys[d.target]),
                      label: Text(d.label),
                    ),
                ],
              ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: KeyedSubtree(
                  key: ValueKey(_index),
                  child: _pages[_index],
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: bp == AppBreakpoint.desktop
            ? null
            : NavigationBar(
                selectedIndex: _index,
                onDestinationSelected: showingTour
                    ? (_) {}
                    : (i) => setState(() => _index = i),
                destinations: [
                  for (final d in _destinations)
                    NavigationDestination(
                      icon: Icon(d.icon, key: _navKeys[d.target]),
                      label: d.label,
                    ),
                ],
              ),
        floatingActionButton: _index == 1
            ? FloatingActionButton.extended(
                key: _addKey,
                onPressed: showingTour
                    ? null
                    : () => TransactionsScreen.showAddActions(context, repo),
                backgroundColor: ZenthoColors.tealDeep,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add),
                label: const Text('Add'),
              )
            : _index == 5
            ? FloatingActionButton.extended(
                key: const Key('add-holding-fab'),
                onPressed: showingTour
                    ? null
                    : () => InvestmentsScreen.showEditor(context, repo),
                backgroundColor: ZenthoColors.tealDeep,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add),
                label: const Text('Holding'),
              )
            : null,
      ),
    );

    return Stack(
      children: [
        ExcludeSemantics(excluding: showingTour, child: shell),
        if (showingTour)
          WalkthroughOverlay(
            step: tour!.current,
            index: tour.index,
            count: tour.steps.length,
            targetKey: _targetKey(tour.current.target, bp),
            onNext: tour.next,
            onBack: tour.back,
            onSkip: tour.finish,
          ),
      ],
    );
  }

  GlobalKey? _targetKey(WalkthroughTarget? target, AppBreakpoint bp) {
    if (target == null) return null;
    if (target == WalkthroughTarget.add) return _addKey;
    if (target == WalkthroughTarget.accounts) {
      return bp == AppBreakpoint.phone ? null : _accountsKey;
    }
    if (target == WalkthroughTarget.user) return _userKey;
    return _navKeys[target];
  }

  void _openExtra(BuildContext context, Widget page) {
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (_, animation, _) =>
            FadeTransition(opacity: animation, child: page),
        transitionDuration: const Duration(milliseconds: 250),
      ),
    );
  }
}
