import 'package:flutter_test/flutter_test.dart';
import 'package:zentho/legal/zentho_legal.dart';

void main() {
  test('default legal URLs are the zentho-site pages', () {
    expect(
      ZenthoLegal.privacyPolicyUrl,
      'https://michaelady.github.io/zentho-site/privacy.html',
    );
    expect(
      ZenthoLegal.accountDeletionUrl,
      'https://michaelady.github.io/zentho-site/delete-account.html',
    );
    expect(
      ZenthoLegal.disclaimerUrl,
      'https://michaelady.github.io/zentho-site/disclaimer.html',
    );
    expect(ZenthoLegal.privacyPolicyUri.isScheme('https'), isTrue);
    expect(ZenthoLegal.accountDeletionUri.isScheme('https'), isTrue);
    expect(ZenthoLegal.disclaimerUri.isScheme('https'), isTrue);
  });
}
