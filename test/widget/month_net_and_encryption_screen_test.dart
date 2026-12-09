import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zentho/data/repositories/finance_repository.dart';
import 'package:zentho/domain/models/models.dart';
import 'package:zentho/domain/services/money_math.dart';
import 'package:zentho/domain/services/recurrence_period.dart';
import 'package:zentho/features/budgets/budgets_screen.dart';
import 'package:zentho/features/dashboard/dashboard_screen.dart';
import 'package:zentho/features/settings/settings_screen.dart';
import 'package:zentho/widgets/money_text.dart';

Future<FinanceRepository> _exampleRepo() async {
  SharedPreferences.setMockInitialValues({});
  final repo = FinanceRepository(refreshRatesOnInit: false);
  await repo.init();
  final you = repo.profiles.first;
  final now = DateTime.now();
  final month = MoneyMath.monthKey(now);
  repo.settings = AppSettings(
    mainCurrency: 'CHF',
    activeProfileId: you.id,
    onboardingComplete: true,
  );
  repo.rates = const [
    CurrencyRate(code: 'CHF', rateToMain: 1),
    CurrencyRate(code: 'USD', rateToMain: 1),
  ];
  final salary = SpendCategory.create(
    name: 'Salary',
    iconName: 'pay',
    colorHex: 1,
    isIncome: true,
  );
  final rent = SpendCategory.create(
    name: 'Rent',
    iconName: 'home',
    colorHex: 1,
    isIncome: false,
  );
  final fun = SpendCategory.create(
    name: 'Fun',
    iconName: 'fun',
    colorHex: 1,
    isIncome: false,
  );
  final checking = Account.create(
    name: 'Checking',
    type: AccountType.checking,
    currencyCode: 'CHF',
    ownerProfileId: you.id,
    visibility: VisibilityScope.shared,
    openingBalance: 48000,
  );
  repo.categories = [salary, rent, fun];
  repo.accounts = [checking];
  repo.transactions = [
    MoneyTransaction.create(
      type: TransactionType.income,
      amount: 9950,
      currencyCode: 'CHF',
      accountId: checking.id,
      categoryId: salary.id,
      ownerProfileId: you.id,
      visibility: VisibilityScope.shared,
      date: DateTime(now.year, now.month, 1),
      isRecurring: true,
      recurrencePeriod: RecurrencePeriod.monthly,
    ),
    MoneyTransaction.create(
      type: TransactionType.expense,
      amount: 9842.99,
      currencyCode: 'CHF',
      accountId: checking.id,
      categoryId: rent.id,
      ownerProfileId: you.id,
      visibility: VisibilityScope.shared,
      date: DateTime(now.year, now.month, 2),
      isRecurring: true,
      recurrencePeriod: RecurrencePeriod.monthly,
    ),
  ];
  repo.budgets = [
    BudgetCategory.create(
      categoryId: fun.id,
      monthKey: month,
      allocated: 282.80,
      visibility: VisibilityScope.shared,
      ownerProfileId: you.id,
    ),
  ];
  repo.loading = false;
  repo.notifyListeners();
  return repo;
}

Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['ZENTHO_SCREENSHOT_DIR'];
  if (dir == null || dir.isEmpty) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const Key('screen-shot')),
    );
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$dir/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
  });
}

Future<void> _loadRoboto() async {
  final root = Platform.environment['FLUTTER_ROOT'] ??
      '${Platform.environment['HOME']}/sdk/flutter';
  final regular = File('$root/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf');
  final medium = File('$root/bin/cache/artifacts/material_fonts/Roboto-Medium.ttf');
  if (!regular.existsSync()) return;
  final loader = FontLoader('Roboto')
    ..addFont(Future.value(ByteData.sublistView(await regular.readAsBytes())))
    ..addFont(
      Future.value(
        ByteData.sublistView(
          await (medium.existsSync() ? medium : regular).readAsBytes(),
        ),
      ),
    );
  await loader.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Home and Budgets show one monthly net; extra password is off', (
    tester,
  ) async {
    await tester.runAsync(_loadRoboto);
    final repo = await _exampleRepo();
    expect(repo.monthCashflow().net, closeTo(107.01, 0.01));
    expect(repo.extraPasswordEncryptionEnabled, isFalse);

    Future<void> pump(Widget screen) {
      return tester.pumpWidget(
        ChangeNotifierProvider<FinanceRepository>.value(
          value: repo,
          child: MaterialApp(
            theme: ThemeData(useMaterial3: true, fontFamily: 'Roboto'),
            home: Scaffold(
              body: RepaintBoundary(
                key: const Key('screen-shot'),
                child: screen,
              ),
            ),
          ),
        ),
      );
    }

    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await pump(const DashboardScreen());
    await tester.pumpAndSettle();
    final home = tester.widget<MoneyText>(find.byKey(const Key('home-available')));
    expect(home.amount, closeTo(107.01, 0.01));
    expect(find.text('Available to spend'), findsOneWidget);
    await _shot(tester, 'home_monthly_net');

    tester.view.physicalSize = const Size(900, 2000);
    await pump(const BudgetsScreen());
    await tester.pumpAndSettle();
    final projected = tester.widget<MoneyText>(
      find.byKey(const Key('projected-monthly-net')),
    );
    final plan = tester.widget<MoneyText>(find.byKey(const Key('budget-plan-net')));
    expect(projected.amount, closeTo(home.amount, 0.001));
    expect(plan.amount, closeTo(-175.79, 0.01));
    expect(find.text('Projected monthly net'), findsOneWidget);
    expect(find.text('Budget plan (not this month’s net)'), findsOneWidget);
    expect(find.text('End of month'), findsOneWidget);
    expect(find.text('End of calendar year'), findsOneWidget);
    await _shot(tester, 'budgets_monthly_net');

    tester.view.physicalSize = const Size(900, 1600);
    await pump(const SettingsScreen());
    await tester.pumpAndSettle();
    final toggle = tester.widget<SwitchListTile>(
      find.byKey(const Key('extra-password-encryption')),
    );
    expect(toggle.value, isFalse);
    expect(find.text('Extra password'), findsOneWidget);
    expect(find.textContaining('Off. The ledger stays in normal app storage'), findsOneWidget);
    await _shot(tester, 'settings_extra_password_off');
  });
}
