import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/book_common/selection/selection_source_ranges.dart';
import 'package:otzaria/plugins/services/reader_selection_service.dart';
import 'package:otzaria/widgets/smart_text/render_settings.dart';

void main() {
  const settings = RenderSettings();

  test('סימן פיסוק אחד אינו מתקבל במקום אחר, גם כשבשניהם אין אותיות', () {
    const raw = 'אמר: רבא, הלכה';
    final colon = const ReaderSelectionService().buildRangeAnchor(
      text: raw,
      startGrapheme: 3,
      endGrapheme: 4,
      layer: 'source',
    )!;
    bool shows(String piece) =>
        sourceRangeShows('ספר', 0, raw, settings, colon, piece);
    expect(shows(':'), isTrue);
    expect(shows(','), isFalse);
  });

  test('ביטוי שחוזר: רמז למקום קובע את המופע, ובלעדיו אין טווח', () {
    const raw = 'אמר: רבא: הלכה';
    List<int>? at(int? column) => selectionSourceRanges(
      bookId: 'ספר',
      lines: const [raw],
      paragraphIndex: 0,
      selectedText: ':',
      anchor: (
        lineStart: null,
        lineEnd: null,
        startColumn: column,
        pointerColumn: null,
      ),
      settings: settings,
    )?.map((r) => r.range.start.grapheme).toList();
    expect(at(raw.lastIndexOf(':')), [raw.lastIndexOf(':')]);
    expect(at(raw.indexOf(':')), [raw.indexOf(':')]);
    expect(at(null), isNull);
  });
}
