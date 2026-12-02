import 'package:flutter_test/flutter_test.dart';
import 'package:zentho/legal/zentho_legal.dart';

void main() {
  test('default privacy and deletion URLs are the hosted pages', () {
    expect(
      ZenthoLegal.privacyPolicyUrl,
      'https://michaelady.github.io/PersonalFinanceTracker/privacy.html',
    );
    expect(
      ZenthoLegal.accountDeletionUrl,
      'https://michaelady.github.io/PersonalFinanceTracker/delete-account.html',
    );
    expect(ZenthoLegal.privacyPolicyUri.isScheme('https'), isTrue);
    expect(ZenthoLegal.accountDeletionUri.isScheme('https'), isTrue);
  });
}
