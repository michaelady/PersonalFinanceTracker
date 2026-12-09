import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'data/repositories/finance_repository.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/settings/extra_password_unlock_screen.dart';
import 'features/shell/app_shell.dart';
import 'features/user/household_join_gate.dart';
import 'features/walkthrough/walkthrough_controller.dart';
import 'theme/zentho_theme.dart';

class ZenthoApp extends StatelessWidget {
  const ZenthoApp({super.key, this.navigatorKey});

  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => WalkthroughController(),
      child: MaterialApp(
        title: 'Zentho',
        navigatorKey: navigatorKey,
        debugShowCheckedModeBanner: false,
        theme: ZenthoTheme.light(),
        builder: (context, child) {
          // fl_chart and other plugins still read the framework Theme.
          // ignore: deprecated_member_use
          return MaterialUiCompatibilityBridge(child: child!);
        },
        home: Consumer<FinanceRepository>(
          builder: (context, repo, _) {
            if (repo.loading) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            if (repo.localLedgerLocked) {
              return const ExtraPasswordUnlockScreen();
            }
            if (!repo.settings.onboardingComplete) {
              // Still wrap so an invite link can jump straight into a household.
              return const HouseholdJoinGate(child: OnboardingScreen());
            }
            return const HouseholdJoinGate(child: AppShell());
          },
        ),
      ),
    );
  }
}
