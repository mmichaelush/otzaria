import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/pdf_book/view/pdf_thumbnails_screen.dart';
import 'package:otzaria/theme/app_density.dart';
import 'package:pdfrx/pdfrx.dart';

import '../design_system/density/density_harness.dart';

class _Controller extends FakePdfPageController {
  _Controller(super.page);
  final _pageListeners = <VoidCallback>{};

  @override
  void addListener(VoidCallback listener) => _pageListeners.add(listener);
  @override
  void removeListener(VoidCallback listener) => _pageListeners.remove(listener);

  void showPage(int target) {
    page = target;
    for (final listener in [..._pageListeners]) {
      listener();
    }
  }
}

/// תמונות העמודים במצומצם: שתי עמודות כשיש להן מקום, וכל מה שתלוי במיקום
/// (גלילה לעמוד הנוכחי, החלפת צפיפות, גרירת רוחב, מקלדת) ממשיך לעבוד.
void main() {
  test('מספר העמודות', () {
    int columns(AppDensity d, double width, {bool portrait = true}) =>
        ThumbnailsView.columnsFor(d, width: width, portraitPages: portrait);
    expect(columns(AppDensity.regular, 1000), 1);
    expect(columns(AppDensity.compact, 259), 1);
    expect(columns(AppDensity.compact, 260), 2);
    expect(columns(AppDensity.compact, 300, portrait: false), 1);
  });

  Rect page(WidgetTester tester, int number) =>
      tester.getRect(find.text('$number'));

  /// כמה עמודים נראים במלואם: התמונה והמספר שמתחתיה.
  int visiblePages(WidgetTester tester, AppDensity density) {
    final area = tester.getRect(find.byType(ThumbnailsView));
    final thumbHeight = ThumbnailsView.thumbHeightFor(density);
    var count = 0;
    for (var number = 1; number <= 30; number++) {
      if (find.text('$number').evaluate().isEmpty) continue;
      final rect = page(tester, number);
      if (rect.bottom <= area.bottom && rect.top - thumbHeight >= area.top) {
        count++;
      }
    }
    return count;
  }

  late PdfDocumentRef ref;

  Future<({DensityHost host, _Controller controller})> open(
    WidgetTester tester, {
    Size size = const Size(280, 470),
    int current = 90,
    bool compact = false,
    double textScale = 1,
    bool ready = true,
    List<int>? navigated,
    ({int startPage, int endPageExclusive}) Function(int page)? shownPagesFor,
  }) async {
    ref = await loadFakePdf(tester, 200);
    final controller = _Controller(current)..ready = ready;
    final host = DensityHost(
      tester,
      size: size,
      compact: compact,
      textScale: textScale,
    );
    await host.pump(
      ThumbnailsView(
        documentRef: ref,
        controller: controller,
        shownPagesFor: shownPagesFor,
        onNavigateToPage: (p) async => navigated?.add(p),
      ),
    );
    return (host: host, controller: controller);
  }

  // גובה הרשימה: החלון פחות שורת הכותרת, הסרגל ולשוניות החלונית.
  for (final (window, listHeight) in const [
    ('1024x600', 470.0),
    ('1366x500', 370.0),
  ]) {
    testWidgets('$window: פי שניים עמודים ויותר, זו לצד זו לפי הכיוון', (
      tester,
    ) async {
      final (:host, controller: _) = await open(
        tester,
        size: Size(280, listHeight),
        // בלי עמוד נוכחי: המסגרת של העמוד המודגש מזיזה את תוכנו בפיקסל.
        ready: false,
      );
      final regular = visiblePages(tester, AppDensity.regular);
      expect(page(tester, 1).center.dx, 140);
      expect(page(tester, 2).top - page(tester, 1).top, 266);

      await host.switchTo(compact: true);
      expect(page(tester, 1).top, page(tester, 2).top);
      expect(page(tester, 1).left, greaterThan(page(tester, 2).left));
      expect(page(tester, 3).top - page(tester, 1).top, 180);
      final compact = visiblePages(tester, AppDensity.compact);
      expect(compact, greaterThanOrEqualTo(regular * 2 + 2));
      debugPrint('M1-15 $window pane 280: visible pages $regular -> $compact');
    });
  }

  testWidgets('התמונה באותו גודל כמו בעמודה אחת', (tester) async {
    final (:host, controller: _) = await open(
      tester,
      size: const Size(250, 470),
      ready: false,
      compact: true,
    );
    final one = tester.getSize(find.byType(AspectRatio).first);
    tester.view.physicalSize = const Size(260, 470);
    await tester.pumpAndSettle();
    expect(page(tester, 1).top, page(tester, 2).top);
    expect(tester.getSize(find.byType(AspectRatio).first), one);
    expect(host.size.width, 250);
  });

  testWidgets('גלילה לעמוד הנוכחי, זוגי ואי-זוגי', (tester) async {
    final (host: _, :controller) = await open(tester, compact: true);
    for (final target in [90, 151, 40, 199, 2]) {
      controller.showPage(target);
      await tester.pumpAndSettle();
      expect(find.text('$target').hitTestable(), findsOneWidget);
      if (target > 4 && target < 196) {
        expect(page(tester, target).center.dy, closeTo(235 + 80, 30));
      }
    }
  });

  testWidgets('החלפת צפיפות וחציית 260 בגרירה: העמוד הנוכחי נשאר', (
    tester,
  ) async {
    final (:host, controller: _) = await open(tester);
    final state = tester.state(find.byType(ThumbnailsView));
    void expectCurrentVisible() {
      expect(find.text('90').hitTestable(), findsOneWidget);
      expect(tester.state(find.byType(ThumbnailsView)), same(state));
    }

    expectCurrentVisible();
    for (final compact in [true, false, true]) {
      await host.switchTo(compact: compact);
      expectCurrentVisible();
    }
    for (final width in [255.0, 300.0, 240.0, 280.0]) {
      tester.view.physicalSize = Size(width, 470);
      await tester.pumpAndSettle();
      expectCurrentVisible();
    }
  });

  testWidgets('גלילה רחוקה מהעמוד הנוכחי נשמרת בחציית מספר העמודות', (
    tester,
  ) async {
    final (:host, controller: _) = await open(tester, current: 5);
    verticalPosition(tester, ThumbnailsView).jumpTo(150 * 266);
    await tester.pumpAndSettle();
    expect(find.text('151').hitTestable(), findsOneWidget);
    for (final compact in [true, false, true, false]) {
      await host.switchTo(compact: compact);
      expect(find.text('151').hitTestable(), findsOneWidget);
    }
  });

  testWidgets('מקלדת: חצים עוברים בין העמודות והשורות, Enter פותח, והפוקוס '
      'נשמר בהחלפת צפיפות', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final navigated = <int>[];
    final (:host, controller: _) = await open(
      tester,
      current: 1,
      compact: true,
      navigated: navigated,
    );
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    await press(LogicalKeyboardKey.tab);
    await press(LogicalKeyboardKey.enter);
    await press(LogicalKeyboardKey.arrowLeft);
    await press(LogicalKeyboardKey.enter);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    expect(navigated, [1, 2, 4]);

    await host.switchTo(compact: false);
    await press(LogicalKeyboardKey.enter);
    expect(navigated.last, 4);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('תצוגת ספר: שני העמודים של הכפולה מודגשים ונראים גם כשהם '
      'בשתי שורות', (tester) async {
    // עם שער הכפולות הן 2-3, 4-5…, ובשתי עמודות כל כפולה חוצה שורה.
    final (host: _, :controller) = await open(
      tester,
      compact: true,
      shownPagesFor: (p) =>
          (startPage: p - p % 2, endPageExclusive: p - p % 2 + 2),
    );
    for (final target in [90, 151, 40]) {
      controller.showPage(target);
      await tester.pumpAndSettle();
      final first = target - target % 2;
      for (var number = first - 1; number <= first + 2; number++) {
        final item = tester.widget<Container>(
          find
              .ancestor(
                of: find.text('$number'),
                matching: find.byType(Container),
              )
              .first,
        );
        final inSpread = number == first || number == first + 1;
        expect(item.decoration != null, inSpread, reason: 'עמוד $number');
        if (inSpread) {
          // לפחות מחצית מהתמונה בתוך הרשימה (גובה 470).
          final bottom = page(tester, number).top;
          expect(bottom - 146 / 2, inInclusiveRange(0, 470));
        }
      }
    }
  });

  testWidgets('אין גלישה בהגדלת טקסט', (tester) async {
    for (final scale in const [1.3, 2.0]) {
      final errors = await collectErrors(() async {
        await open(
          tester,
          size: const Size(260, 370),
          compact: true,
          textScale: scale,
        );
      });
      expect(errors, isEmpty, reason: 'הגדלה $scale');
    }
  });
}
