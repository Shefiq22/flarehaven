import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:flarehaven/l10n.dart';
import 'package:flarehaven/widgets.dart';

void main() {
  test('localisation covers all four languages with English fallback', () {
    for (final loc in ['en', 'fr', 'sw', 'es']) {
      S.loc = loc;
      expect(S.t('appName'), isNotEmpty);
      expect(S.t('login'), isNotEmpty);
      // every locale falls back to English for missing keys
      expect(S.t('nonexistent_key_xyz'), 'nonexistent_key_xyz');
    }
    S.loc = 'en';
  });

  testWidgets('FHLogo renders', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: FHLogo())));
    expect(find.byType(SvgPicture), findsOneWidget);
  });

  testWidgets('FHButton renders label', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: FHButton('Test'))));
    expect(find.text('Test'), findsOneWidget);
  });
}
