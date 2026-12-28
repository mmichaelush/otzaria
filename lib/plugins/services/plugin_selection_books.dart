import 'package:otzaria/data/book_identity.dart';
import 'package:otzaria/plugins/models/plugin_reader_selection.dart';

/// מאיזה ספר אישי או מצורף נמסרה בחירה לתוספים. תוסף שמחזיר אותה בהדגשה עם
/// כותרת בלבד מתכוון לספר הזה, ולא לספר אחר באותה כותרת.
class PluginSelectionBooks {
  PluginSelectionBooks._();

  static const int _maxSelections = 64;
  static final Map<String, String> _books = {};

  static void remember(PluginReaderSelection selection, String? bookUid) {
    if (bookUid == null || BookIdentity.isLibraryKey(bookUid)) return;
    final key = _key(
      selection.bookId,
      selection.sectionIndex,
      selection.sourceRange,
    );
    _books
      ..remove(key)
      ..[key] = bookUid;
    if (_books.length > _maxSelections) _books.remove(_books.keys.first);
  }

  static String? bookOf(
    String bookId,
    int sectionIndex,
    PluginTextRangeAnchor range,
  ) => _books[_key(bookId, sectionIndex, range)];

  static String _key(String bookId, int section, PluginTextRangeAnchor range) =>
      [
        bookId,
        section,
        range.sourceTextHash,
        range.start.grapheme,
        range.end.grapheme,
      ].join('|');
}
