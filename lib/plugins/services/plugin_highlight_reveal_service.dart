import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:otzaria/models/books.dart';
import 'package:otzaria/plugins/models/plugin_book_identity.dart';
import 'package:otzaria/plugins/models/plugin_highlight.dart';

class PluginHighlightRevealService extends ChangeNotifier {
  PluginHighlightRevealService._();

  static final PluginHighlightRevealService instance =
      PluginHighlightRevealService._();

  PluginHighlight? _highlight;
  Timer? _clearTimer;

  PluginHighlight? get highlight => _highlight;
  String? get highlightId => _highlight?.highlightId;

  /// ההדגשה שמובלטת, כשהיא של [book]: ספר אחר באותה כותרת (ספר אישי, ה-PDF
  /// של ספר טקסט) אינו נגלל אליה. הדגשה ישנה בלי מזהה נושאת רק כותרת, שמזהה
  /// ספר רשמי בלבד.
  PluginHighlight? highlightIn(Book book) {
    final highlight = _highlight;
    if (highlight == null ||
        (highlight.pageNumber != null) != (book is PdfBook)) {
      return null;
    }
    final uid = highlight.bookUid;
    final matches = uid == null
        ? highlight.bookId == book.title && book.source.isOfficial
        : uid == PluginBookIdentity.uidOf(book);
    return matches ? highlight : null;
  }

  void reveal(PluginHighlight highlight) {
    _clearTimer?.cancel();
    _highlight = highlight;
    notifyListeners();
    _clearTimer = Timer(const Duration(seconds: 3), clear);
  }

  void clear() {
    _clearTimer?.cancel();
    _clearTimer = null;
    if (_highlight == null) return;
    _highlight = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _clearTimer?.cancel();
    super.dispose();
  }
}
