/// Which real control a step tries to spotlight. A null target is a centered card.
enum WalkthroughTarget {
  home,
  activity,
  add,
  reports,
  budgets,
  goals,
  invest,
  accounts,
  user,
}

class WalkthroughStep {
  const WalkthroughStep({
    required this.title,
    required this.body,
    this.target,
    this.shellIndex,
  });

  final String title;
  final String body;
  final WalkthroughTarget? target;

  /// Tab to show before measuring [target]. Null leaves the current tab.
  final int? shellIndex;
}

/// Copy stays inside what the app actually does.
abstract final class WalkthroughSteps {
  static const all = <WalkthroughStep>[
    WalkthroughStep(
      title: 'Home',
      body:
          'This month’s calm number is income minus expenses, including '
          'recurring items. Budgets shows the same number as Projected '
          'monthly net. Net worth sits just below.',
      target: WalkthroughTarget.home,
      shellIndex: 0,
    ),
    WalkthroughStep(
      title: 'Activity',
      body:
          'Income, spending, and transfers are listed here. Tap a row to edit it.',
      target: WalkthroughTarget.activity,
      shellIndex: 1,
    ),
    WalkthroughStep(
      title: 'Add a transaction',
      body: 'Add records income, spending, or a transfer.',
      target: WalkthroughTarget.add,
      shellIndex: 1,
    ),
    WalkthroughStep(
      title: 'Reports',
      body: 'Spend by category and cash flow, in your main currency.',
      target: WalkthroughTarget.reports,
      shellIndex: 2,
    ),
    WalkthroughStep(
      title: 'Budgets',
      body:
          'This month’s net matches Home. The forecast balances are separate: '
          'they also subtract leftover budget room and typical one-offs.',
      target: WalkthroughTarget.budgets,
      shellIndex: 3,
    ),
    WalkthroughStep(
      title: 'Goals',
      body:
          'Set a target and see progress. Zentho does not suggest how much to save.',
      target: WalkthroughTarget.goals,
      shellIndex: 4,
    ),
    WalkthroughStep(
      title: 'Invest',
      body:
          'Holdings count toward net worth. Prices are delayed. This is a record, '
          'not investment advice.',
      target: WalkthroughTarget.invest,
      shellIndex: 5,
    ),
    WalkthroughStep(
      title: 'Accounts',
      body:
          'Balances live on accounts, each in its own currency. On a wide screen, '
          'Accounts is in the top bar. On a phone, open it from Settings.',
      target: WalkthroughTarget.accounts,
    ),
    WalkthroughStep(
      title: 'Shared and personal',
      body:
          'Shared entries are for the household. Private entries stay with the '
          'active profile. Settings has Show shared and Show private.',
    ),
    WalkthroughStep(
      title: 'What Zentho is',
      body:
          'Zentho is a personal finance tracker. It does not hold, send, or receive '
          'money, and it is not financial advice. An account is optional. An extra '
          'password is off unless you turn it on in Settings. If you turn it on, '
          'save the recovery key. A forgotten extra password cannot be reset. '
          'The disclaimer, privacy policy, and Replay walkthrough are in Settings.',
      target: WalkthroughTarget.user,
    ),
  ];
}
