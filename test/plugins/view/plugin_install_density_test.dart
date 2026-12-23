// דיאלוג הרשאות התוסף בצפיפות מצומצמת: הרווחים קטנים, והגובה הקבוע (#7943)
// נשאר כמו שהוא.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/plugins/models/plugin_manifest.dart';
import 'package:otzaria/plugins/view/plugin_install_screen.dart';
import 'package:otzaria/settings/widgets/settings_card.dart';

import '../../design_system/responsive/responsive_harness.dart';
import '../../support/golden_fonts.dart';

final _manifest = PluginManifest.fromJson({
  'id': 'density.example',
  'name': 'תוסף לדוגמה',
  'version': '2.0.0',
  'entrypoint': 'index.html',
  'author': 'צוות הפיתוח',
  'description': 'כלי עזר לעבודה עם התוכנה.',
  'permissions': [
    'library.books.read',
    'reader.open',
    'bookmarks.read',
    'app.run_on_startup',
  ],
});

typedef _Measure = ({double dialog, double extent, double tail});

Future<_Measure> _measure(
  WidgetTester tester,
  ResponsiveViewport viewport,
) async {
  final run = await pumpResponsive(
    tester,
    viewport,
    (_) => PluginInstallScreen(
      manifest: _manifest,
      tempDirPath: '',
      onConfirm: (_) {},
      onCancel: () {},
    ),
  );
  run.release();
  expectVisible(tester, run, find.text('התקן'), name: 'התקן');
  expectVisible(tester, run, find.text('ביטול'), name: 'ביטול');
  final position = tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position;
  position.jumpTo(position.maxScrollExtent);
  await tester.pump();
  final lastCard = tester.getRect(find.byType(SettingsCard).last);
  final body = tester.getRect(find.byType(SingleChildScrollView).first);
  final surface = find
      .descendant(of: find.byType(Dialog), matching: find.byType(Material))
      .first;
  run.release();
  run.expectClean();
  return (
    dialog: tester.getSize(surface).height,
    extent: position.maxScrollExtent + position.viewportDimension,
    tail: body.bottom - lastCard.bottom,
  );
}

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('רגיל: 32 מתחת לכרטיס האחרון; מצומצם: 16, באותו גובה דיאלוג', (
    tester,
  ) async {
    final regular = await _measure(tester, const ResponsiveViewport(1366, 768));
    final compact = await _measure(
      tester,
      const ResponsiveViewport(1366, 768, compact: true),
    );
    debugPrint('MEASURE install | regular $regular | compact $compact');
    expect(regular.dialog, 560);
    expect(compact.dialog, 560);
    expect(regular.tail, 32);
    expect(compact.tail, 16);
    expect(compact.extent, lessThan(regular.extent));
  }, variant: TargetPlatformVariant.only(goldenPlatform));

  for (final viewport in const [
    ResponsiveViewport(1366, 500, compact: true),
    ResponsiveViewport(800, 600, compact: true, textScale: 1.3),
    ResponsiveViewport(360, 800, compact: true, touch: true),
    ResponsiveViewport(360, 800, compact: true, touch: true, textScale: 2),
  ]) {
    testWidgets(
      'מצומצם ב-$viewport: הכפתורים גלויים ואין גלישה',
      (tester) => _measure(tester, viewport),
      variant: TargetPlatformVariant.only(
        viewport.touch ? TargetPlatform.android : goldenPlatform,
      ),
    );
  }
}
