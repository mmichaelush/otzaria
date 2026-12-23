import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/widgets/navigation/search_pane_base.dart';
import 'package:otzaria/widgets/text/otzaria_search_field.dart';

import '../../design_system/density/density_harness.dart';

/// הריפודים של לשונית "חיפוש בספר" לפי הצפיפות: פחות גובה לפני התוצאה הראשונה.
void main() {
  late TextEditingController controller;
  late FocusNode focusNode;

  setUp(() {
    controller = TextEditingController(text: 'שבת');
    focusNode = FocusNode();
  });
  tearDown(() {
    controller.dispose();
    focusNode.dispose();
  });

  Widget pane() => SearchPaneBase(
    searchController: controller,
    focusNode: focusNode,
    resultCountString: '12 תוצאות',
    resetSearchCallback: () {},
    hintText: 'חיפוש בספר',
    isNoResults: false,
    resultsWidget: ListView(
      padding: EdgeInsets.zero,
      children: [
        for (var i = 0; i < 40; i++)
          SizedBox(key: ValueKey('r$i'), height: 40, child: Text('תוצאה $i')),
      ],
    ),
  );

  double firstResultTop(WidgetTester tester) =>
      tester.getRect(find.byKey(const ValueKey('r0'))).top;

  for (final height in const [600.0, 500.0]) {
    testWidgets('בגובה ${height.toInt()}: התוצאה הראשונה עולה במצומצם, '
        'והשדה, הטקסט והפוקוס נשמרים', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final host = DensityHost(tester, size: Size(280, height));
      await host.pump(pane());
      focusNode.requestFocus();
      await tester.pumpAndSettle();
      final field = find.byType(OtzariaSearchField);
      final regular = firstResultTop(tester);
      final regularField = tester.getSize(field);
      expect(tester.getTopLeft(field), const Offset(8, 8));

      await host.switchTo(compact: true);
      final compact = firstResultTop(tester);
      final compactField = tester.getSize(field);
      expect(tester.getTopLeft(field), const Offset(8, 4));
      expect(compactField.width, regularField.width);
      // 8 מהשדה, 4 משורת המונה ו-2 מעל הרשימה, מעבר לגובה השדה עצמו.
      expect(
        regular - compact,
        14 + regularField.height - compactField.height,
      );
      expect(controller.text, 'שבת');
      expect(focusNode.hasFocus, isTrue);
      debugPrint('M1-12 height $height: first result top $regular -> $compact');

      await host.switchTo(compact: false);
      expect(firstResultTop(tester), regular);
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('אין גלישה בחלונית צרה ובהגדלת טקסט', (tester) async {
    for (final scale in const [1.0, 1.3, 2.0]) {
      final host = DensityHost(
        tester,
        size: const Size(220, 500),
        textScale: scale,
        compact: true,
      );
      final errors = await collectErrors(() => host.pump(pane()));
      expect(errors, isEmpty, reason: 'הגדלה $scale');
    }
  });
}
