import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/pdf_book/highlights/pdf_highlight_geometry.dart';
import 'package:pdfrx/pdfrx.dart';

void main() {
  group('graphemeRangeCovering', () {
    test('היסטי UTF-16 של טקסט העמוד מתורגמים ל-graphemes', () {
      expect(graphemeRangeCovering('אב גד', 3, 5), (start: 3, end: 5));
    });

    test('אות שנבחרה בלי הניקוד שלה נכללת כולה', () {
      // "בְּ" היא grapheme אחד של שלוש יחידות קוד.
      const text = 'א בְּרֵאשִׁית';
      expect(graphemeRangeCovering(text, 2, 3), (start: 2, end: 3));
      expect(graphemeRangeCovering(text, 3, 4), (start: 2, end: 3));
    });

    test('טווח ריק או הפוך אינו נותן דבר', () {
      expect(graphemeRangeCovering('אב', 1, 1), isNull);
      expect(graphemeRangeCovering('אב', 2, 1), isNull);
    });
  });

  group('joinedLineRects', () {
    // בקואורדינטות התצוגה: y גדל כלפי מטה.
    Rect word(double left, double right, {double top = 100}) =>
        Rect.fromLTRB(left, top, right, top + 10);

    test('מילים של שורה אחת הן מלבן אחד, כולל הרווחים', () {
      expect(
        joinedLineRects([word(100, 130), word(135, 160), word(166, 200)]),
        [const Rect.fromLTRB(100, 100, 200, 110)],
      );
    });

    test('שורות, טורים ומילה גבוהה ביניהן נשארים נפרדים', () {
      expect(
        joinedLineRects([word(100, 200), word(100, 180, top: 115)]),
        hasLength(2),
      );
      expect(joinedLineRects([word(50, 150), word(300, 400)]), hasLength(2));
      expect(
        joinedLineRects([
          word(100, 150),
          const Rect.fromLTRB(155, 100, 175, 125),
          word(100, 150, top: 115),
        ]),
        hasLength(3),
      );
    });

    test('שברים ריקים נשמטים', () {
      expect(joinedLineRects([Rect.zero]), isEmpty);
    });
  });

  test('בעמוד מסובב השורה מאוחדת לפני הסיבוב, ולחיצה בתוכה פוגעת', () {
    // בקואורדינטות העמוד: y גדל כלפי מעלה.
    PdfRect word(double left, double right) => PdfRect(left, 700, right, 690);
    final page = _TurnedPage();
    final words = [word(100, 130), word(135, 160), word(166, 200)];
    final line = pdfHighlightLines(words).single.toRect(page: page);
    expect(line.width, closeTo(10, 0.001));
    expect(line.height, closeTo(100, 0.001));
    for (final word in words) {
      expect(line.inflate(1).contains(word.toRect(page: page).center), isTrue);
    }
  });

  test('רדיוס הפינות: גם שורה נמוכה מאוד מצוירת בלי להיכשל', () {
    for (final height in [0.0, 0.5, 2.0, 2.9, 3.0]) {
      expect(
        pdfHighlightRadius(8, height),
        inInclusiveRange(0, height / 3),
        reason: '$height',
      );
    }
    expect(pdfHighlightRadius(9, 18), 6);
    expect(pdfHighlightRadius(4, 18), 4);
  });
}

/// עמוד שסובב רבע סיבוב, בגודל A4 בנקודות.
class _TurnedPage extends Fake implements PdfPage {
  @override
  PdfPageRotation get rotation => PdfPageRotation.clockwise90;

  @override
  double get width => 842;

  @override
  double get height => 595;
}
