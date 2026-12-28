import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:otzaria/book_common/text_anchor/anchor_paragraphs.dart';
import 'package:otzaria/core/messages/notes_messages.dart';
import 'package:otzaria/personal_notes/models/personal_note.dart';
import 'package:otzaria/personal_notes/storage/personal_notes_database.dart';
import 'package:otzaria/personal_notes/utils/note_anchor_utils.dart';
import 'package:otzaria/personal_notes/utils/note_collection_utils.dart';
import 'package:otzaria/personal_notes/utils/note_locator.dart';
import 'package:otzaria/personal_notes/utils/note_text_utils.dart';
import 'package:otzaria/personal_notes/utils/personal_note_source_selection.dart';
import 'package:otzaria/personal_notes/utils/personal_notes_book_key.dart';
import 'package:otzaria/utils/text/text_manipulation.dart' as text_utils;

class PersonalNotesService {
  final PersonalNotesDatabase _database;
  final Random _random;

  PersonalNotesService({PersonalNotesDatabase? database, Random? random})
    : _database = database ?? PersonalNotesDatabase.instance,
      _random = random ?? Random();

  /// טוען תוכן דרך [loadBookContent] רק ליישוב הערות טקסט; בהיעדרו משתמש
  /// ב-[bookContent]. הערות על הספר כולו ועוגני PDF אינם דורשים תוכן.
  /// [sharesKey] — כמה ספרים חולקים את [bookId], והמיקום שחושב אינו נשמר.
  Future<List<PersonalNote>> loadNotes({
    required String bookId,
    String bookContent = '',
    Future<String> Function()? loadBookContent,
    Future<bool> Function()? sharesKey,
  }) async {
    var notes = await _database.loadNotes(bookId);
    if (notes.isEmpty) return notes;
    final needsContent = notes.any(
      (note) => !note.isBookNote && note.pdfAnchor == null,
    );
    if (!needsContent) return notes;
    var content = bookContent;
    if (loadBookContent != null) {
      content = await loadBookContent();
      // ייבוא שומר כתיבות לפני פרסום ההתראות, ולכן צריך snapshot עדכני.
      notes = await _database.loadNotes(bookId);
    }
    final locator = _locator(splitBookContentIntoLines(content), bookId);
    var located = [for (final note in notes) _locate(locator, note, content)];
    // המפתח משותף לכמה ספרים: הערה שאינה בטקסט הזה יכולה להיות של ספר אחר,
    // ומה שחושב כאן אינו נכתב עליה.
    if (sharesKey != null && await sharesKey()) {
      return sortPersonalNotes(located);
    }
    // הערה שנערכה בחלון אחר בזמן החישוב אינה נדרסת, ומחושבת שוב.
    for (var round = 0; round < _saveRounds; round++) {
      final changed = [
        for (final (i, note) in notes.indexed)
          if (located[i] != note) (was: note, now: located[i]),
      ];
      if (changed.isEmpty) break;
      final skipped = await _database.updateNoteLocations(changed);
      if (skipped.isEmpty) break;
      notes = await _database.loadNotes(bookId);
      located = [for (final note in notes) _locate(locator, note, content)];
    }
    return sortPersonalNotes(located);
  }

  static const int _saveRounds = 3;

  NoteLocator _locator(List<String> lines, String bookId) =>
      NoteLocator(AnchorParagraphs(lines), bookTitle: _bookTitle(bookId));

  /// הערות בלי מיקום שכבר חופשו בטקסט הזה של הספר: אין טעם לסרוק אותו שוב
  /// בכל פתיחה.
  static ({(int, int) text, Set<PersonalNote> notes})? _searched;

  PersonalNote _locate(NoteLocator locator, PersonalNote note, String content) {
    if (note.status != PersonalNoteStatus.missing) return locator.locate(note);
    final text = (content.length, content.hashCode);
    final notes = _searched?.text == text ? _searched!.notes : null;
    if (notes != null && notes.contains(note)) return note;
    final now = locator.locate(note);
    if (now.status == PersonalNoteStatus.missing) {
      if (notes != null) {
        notes.add(now);
      } else {
        _searched = (text: text, notes: {now});
      }
    }
    return now;
  }

  Future<List<PersonalNote>> addNote({
    required String bookId,
    required String bookContent,
    required int? lineNumber,
    required String content,
    required String contentPlain,
    required PersonalNoteContentFormat contentFormat,
    List<String> tags = const [],
    String? selectedText,
    int? selectionColumn,
    String? sourceSelectedText,
    int? sourceSelectionOffset,
    bool punctuationHidden = false,
    PdfNoteAnchor? pdfAnchor,
    int? occurrenceIndex,
    bool requireWordAnchor = false,
    int? endLineNumber,
  }) async {
    await createNote(
      bookId: bookId,
      bookContent: bookContent,
      lineNumber: lineNumber,
      content: content,
      contentPlain: contentPlain,
      contentFormat: contentFormat,
      tags: tags,
      selectedText: selectedText,
      selectionColumn: selectionColumn,
      sourceSelectedText: sourceSelectedText,
      sourceSelectionOffset: sourceSelectionOffset,
      punctuationHidden: punctuationHidden,
      pdfAnchor: pdfAnchor,
      occurrenceIndex: occurrenceIndex,
      requireWordAnchor: requireWordAnchor,
      endLineNumber: endLineNumber,
    );
    return _database.loadNotes(bookId);
  }

  /// אישור השמירה תלוי בכתיבה בלבד; כשל ברענון אינו מצדיק הוספה חוזרת.
  ///
  /// [lineNumber] null — הערה על הספר כולו. [endLineNumber] — הערה על השורות
  /// [lineNumber]..[endLineNumber]; בחירה שחוצה שורות מזוהה גם בלעדיו.
  /// [occurrenceIndex] בוחר מופע של [selectedText] בשורה (מ-0). עם
  /// [requireWordAnchor] בחירה שלא אותרה בשורה זורקת [NoteWordsNotFoundError]
  /// במקום ליצור הערה על השורה כולה.
  Future<PersonalNote> createNote({
    required String bookId,
    required String bookContent,
    required int? lineNumber,
    required String content,
    required String contentPlain,
    required PersonalNoteContentFormat contentFormat,
    List<String> tags = const [],
    String? selectedText,
    int? selectionColumn,
    String? sourceSelectedText,
    int? sourceSelectionOffset,
    bool punctuationHidden = false,
    PdfNoteAnchor? pdfAnchor,
    int? occurrenceIndex,
    bool requireWordAnchor = false,
    int? endLineNumber,
  }) async {
    if (lineNumber == null) {
      return _insertNew(
        bookId: bookId,
        status: PersonalNoteStatus.book,
        content: content,
        contentPlain: contentPlain,
        contentFormat: contentFormat,
        tags: tags,
      );
    }
    if (bookId == PersonalNote.generalBookId) {
      throw ArgumentError.value(lineNumber, 'lineNumber', 'general note');
    }
    final lines = splitBookContentIntoLines(bookContent);
    // ספר ללא תוכן טקסטואלי (PDF): lineNumber הוא מספר עמוד ונשמר כפי שהוא,
    // אחרת כיווץ ל-1 היה מאחד את כל ההערות לעמוד הראשון.
    var normalizedLineNumber =
        pdfAnchor?.pageNumber ?? _lineInBook(lines, lineNumber);
    if (lines.isNotEmpty &&
        pdfAnchor == null &&
        sourceSelectedText != null &&
        sourceSelectionOffset != null) {
      (normalizedLineNumber, sourceSelectionOffset) = _lineOfOffset(
        lines,
        normalizedLineNumber,
        sourceSelectionOffset,
      );
    }

    // Use selectedText if provided, otherwise extract display text from the line
    // Always remove nikud and te'amim from the display title
    final trimmedSelectedText = selectedText?.trim();
    final hasSelection =
        trimmedSelectedText != null && trimmedSelectedText.isNotEmpty;

    // עיגון לפי מילים: כשנבחר טקסט ספציפי, מחשבים offset והקשר בשורה הגולמית.
    // ללא בחירה — ההערה נחשבת הערת-שורה-שלמה (anchorText = null).
    final paragraphs = AnchorParagraphs(lines);
    final anchor = hasSelection && lines.isNotEmpty && pdfAnchor == null
        ? _uniqueWordAnchor(
            paragraphs,
            normalizedLineNumber - 1,
            selectedText: sourceSelectedText ?? trimmedSelectedText,
            fromSource: sourceSelectedText != null,
            selectionColumn: selectionColumn,
            sourceSelectionOffset: sourceSelectionOffset,
            punctuationHidden: punctuationHidden,
            occurrenceIndex: occurrenceIndex,
          )
        : null;
    final canSpan = lines.isNotEmpty && pdfAnchor == null && anchor == null;
    var lastLine = canSpan && endLineNumber != null
        ? endLineNumber.clamp(normalizedLineNumber, lines.length)
        : null;
    var wholeLines = lastLine != null;
    if (canSpan && lastLine == null && hasSelection) {
      final selected = _selectionEndLine(
        lines,
        normalizedLineNumber,
        sourceSelectedText ?? trimmedSelectedText,
      );
      lastLine = selected?.end;
      wholeLines = selected?.wholeLines ?? false;
    }
    final isRange = lastLine != null && lastLine > normalizedLineNumber;
    if (requireWordAnchor && anchor == null) {
      throw NoteWordsNotFoundError(
        lineNumber: lines.isEmpty ? null : normalizedLineNumber,
        endLineNumber: isRange ? lastLine : null,
        wholeLines: isRange && wholeLines,
      );
    }

    // הערת שורה מקבלת את תחילת השורה: כותרת של מילים שלא אותרו נראתה כהערה
    // עליהן, והסימון היה על כל השורה.
    final displayTitle = hasSelection && (anchor != null || lines.isEmpty)
        ? removeHebrewDiacritics(trimmedSelectedText)
        : pdfAnchor != null
        ? ''
        : extractDisplayTextFromLines(
            lines,
            normalizedLineNumber,
            excludeBookTitle: _bookTitle(bookId),
          );

    return _insertNew(
      bookId: bookId,
      status: PersonalNoteStatus.located,
      lineNumber: normalizedLineNumber,
      endLineNumber: isRange ? lastLine : null,
      displayTitle: displayTitle,
      anchor: anchor,
      pdfAnchor: pdfAnchor,
      paragraphs: paragraphs,
      content: content,
      contentPlain: contentPlain,
      contentFormat: contentFormat,
      tags: tags,
    );
  }

  /// [line] כפי שהוא: שורה שאינה בספר מעידה שהוא אינו הטקסט שנקרא, והשורה
  /// האחרונה אינה תחליף לה. בספר בלי טקסט (PDF) זהו מספר עמוד.
  static int _lineInBook(List<String> lines, int line) {
    if (lines.isEmpty) return max(1, line);
    if (line < 1 || line > lines.length) {
      throw ArgumentError.value(line, 'lineNumber', 'outside the book');
    }
    return line;
  }

  /// [note] עם הראיות לשורות שלה ב-[paragraphs].
  PersonalNote _withEvidence(PersonalNote note, AnchorParagraphs paragraphs) =>
      !note.hasLocation ||
          note.pdfAnchor != null ||
          note.lastLineNumber! > paragraphs.length
      ? note
      : note.copyWith(
          evidence: NoteLocator(
            paragraphs,
            bookTitle: _bookTitle(note.bookId),
          ).evidenceFor(note),
        );

  Future<PersonalNote> _insertNew({
    required String bookId,
    required PersonalNoteStatus status,
    int? lineNumber,
    int? endLineNumber,
    String? displayTitle,
    _WordAnchor? anchor,
    PdfNoteAnchor? pdfAnchor,
    AnchorParagraphs? paragraphs,
    required String content,
    required String contentPlain,
    required PersonalNoteContentFormat contentFormat,
    required List<String> tags,
  }) async {
    final now = DateTime.now();
    var newNote = PersonalNote(
      id: _generateId(),
      bookId: bookId,
      lineNumber: lineNumber,
      endLineNumber: endLineNumber,
      displayTitle: displayTitle,
      anchorText: anchor?.text,
      anchorPrefix: anchor?.prefix,
      anchorSuffix: anchor?.suffix,
      anchorStart: anchor?.start,
      anchorEnd: anchor?.end,
      pdfAnchor: pdfAnchor,
      lastKnownLineNumber: null,
      status: status,
      content: content.trimRight(),
      contentPlain: contentPlain.trimRight(),
      contentFormat: contentFormat,
      tags: normalizePersonalNoteTags(tags),
      createdAt: now,
      updatedAt: now,
    );
    if (paragraphs != null) newNote = _withEvidence(newNote, paragraphs);

    await _database.insertNote(newNote);
    return newNote;
  }

  /// השורה וההיסט שבה, כש-[offset] נמדד בטקסט של כמה שורות מ-[line] ואילך,
  /// שמוצגות יחד עם `<br>` ביניהן (קטע מפרש).
  (int, int) _lineOfOffset(List<String> lines, int line, int offset) {
    var at = offset, current = line;
    while (current < lines.length) {
      final length = text_utils.stripHtmlIfNeeded(lines[current - 1]).length;
      if (at < length) return (current, at);
      at -= length + 1;
      current++;
      if (at < 0) return (current, 0);
    }
    return at < text_utils.stripHtmlIfNeeded(lines[current - 1]).length
        ? (current, at)
        : (line, offset);
  }

  /// השורה האחרונה של בחירה שמתחילה בשורה [start] וממשיכה בשורות הבאות, והאם
  /// הבחירה היא השורות בשלמותן.
  ({int end, bool wholeLines})? _selectionEndLine(
    List<String> lines,
    int start,
    String selected,
  ) {
    final needle = normalizeAnchorText(selected);
    if (needle.isEmpty) return null;
    final first = projectLine(lines[start - 1]).normalized.trim();
    final joined = StringBuffer(first);
    for (var end = start + 1; end <= lines.length; end++) {
      joined
        ..write(' ')
        ..write(projectLine(lines[end - 1]).normalized.trim());
      final text = joined.toString();
      final at = text.indexOf(needle);
      if (at >= 0) {
        return at < first.length
            ? (end: end, wholeLines: at == 0 && text.length == needle.length)
            : null;
      }
      if (text.length - first.length > needle.length + 1) return null;
    }
    return null;
  }

  Future<List<PersonalNote>> updateNote({
    required String bookId,
    required String bookContent,
    required String noteId,
    String? content,
    String? contentPlain,
    PersonalNoteContentFormat? contentFormat,
    List<String>? tags,
  }) async {
    await persistNote(
      bookId: bookId,
      bookContent: bookContent,
      noteId: noteId,
      content: content,
      contentPlain: contentPlain,
      contentFormat: contentFormat,
      tags: tags,
    );
    return loadNotes(bookId: bookId, bookContent: bookContent);
  }

  /// העריכה נשמרת לפני אישור הסגירה, בלי לחייב רענון של יתר הערות הספר.
  Future<PersonalNote> persistNote({
    required String bookId,
    required String bookContent,
    required String noteId,
    String? content,
    String? contentPlain,
    PersonalNoteContentFormat? contentFormat,
    List<String>? tags,
  }) async {
    final note = await _database.getNote(noteId);
    if (note == null) {
      throw StateError(NotesMessages.noteNoLongerExists);
    }
    if (note.bookId != bookId) {
      throw StateError(NotesMessages.noteMovedToDifferentBook);
    }

    final nextTags = tags == null ? note.tags : normalizePersonalNoteTags(tags);
    final tagsChanged = !listEquals(nextTags, note.tags);
    if (tags != null &&
        (content ?? note.content) == note.content &&
        (contentPlain ?? note.contentPlain) == note.contentPlain &&
        (contentFormat ?? note.contentFormat) == note.contentFormat) {
      if (!tagsChanged) return note;
      final updatedNote = note.copyWith(
        tags: nextTags,
        updatedAt: DateTime.now(),
      );
      await _database.updateNote(updatedNote);
      return updatedNote;
    }

    final nextContent = content?.trimRight() ?? note.content;
    final nextContentPlain = contentPlain?.trimRight() ?? note.contentPlain;
    final nextContentFormat = contentFormat ?? note.contentFormat;
    final hasChanges =
        nextContent != note.content ||
        nextContentPlain != note.contentPlain ||
        nextContentFormat != note.contentFormat ||
        tagsChanged;
    final edited = note.copyWith(
      content: nextContent,
      contentPlain: nextContentPlain,
      contentFormat: nextContentFormat,
      tags: nextTags,
      // פתיחה ושמירה ללא שינוי אינן עריכה ואינן משנות את מועד העדכון.
      updatedAt: hasChanges ? DateTime.now() : note.updatedAt,
    );
    final updatedNote = _locator(
      splitBookContentIntoLines(bookContent),
      bookId,
    ).locate(edited);

    await _database.updateNote(updatedNote);
    return updatedNote;
  }

  Future<List<PersonalNote>> deleteNote({
    required String bookId,
    required String noteId,
  }) async {
    await removeNote(noteId: noteId);
    return await _database.loadNotes(bookId);
  }

  /// אישור המחיקה אינו תלוי בקריאת הרשימה שאחריה.
  Future<void> removeNote({required String noteId}) =>
      _database.deleteNote(noteId);

  Future<List<PersonalNote>> repositionNote({
    required String bookId,
    required String bookContent,
    required String noteId,
    required int lineNumber,
    PdfNoteAnchor? pdfAnchor,
  }) async {
    await moveNote(
      bookId: bookId,
      bookContent: bookContent,
      noteId: noteId,
      lineNumber: lineNumber,
      pdfAnchor: pdfAnchor,
    );
    return _database.loadNotes(bookId);
  }

  /// מחזיר את ההערה לאחר כתיבת המיקום, בלי לטעון את יתר הערות הספר.
  Future<PersonalNote> moveNote({
    required String bookId,
    required String bookContent,
    required String noteId,
    required int lineNumber,
    PdfNoteAnchor? pdfAnchor,
  }) async {
    final note = await _database.getNote(noteId);
    if (note == null) {
      throw StateError(NotesMessages.noteNoLongerExists);
    }
    if (note.bookId != bookId) {
      throw StateError(NotesMessages.noteMovedToDifferentBook);
    }

    final lines = splitBookContentIntoLines(bookContent);
    // ספר ללא תוכן טקסטואלי (PDF): lineNumber הוא מספר עמוד ונשמר כפי שהוא,
    // אחרת כיווץ ל-1 היה מאחד את כל ההערות לעמוד הראשון.
    final normalizedLineNumber =
        pdfAnchor?.pageNumber ?? _lineInBook(lines, lineNumber);
    final newDisplayTitle = pdfAnchor != null
        ? ''
        : extractDisplayTextFromLines(
            lines,
            normalizedLineNumber,
            excludeBookTitle: _bookTitle(bookId),
          );
    final now = DateTime.now();

    final moved = note.copyWith(
      lineNumber: normalizedLineNumber,
      displayTitle: newDisplayTitle,
      // מיקום ידני מחדש הופך את ההערה להערת-שורה-שלמה (אין עוד מילים מעוגנות).
      clearAnchor: true,
      clearEndLineNumber: true,
      pdfAnchor: pdfAnchor,
      clearPdfAnchor: pdfAnchor == null,
      clearLastKnownLineNumber: true,
      status: PersonalNoteStatus.located,
      updatedAt: now,
    );
    final updatedNote = _withEvidence(moved, AnchorParagraphs(lines));

    await _database.updateNote(updatedNote);
    return updatedNote;
  }

  /// משנה את מיקום [noteId] ל-[scope]: book — הספר כולו; lines — השורות
  /// [lineNumber]..[endLineNumber]; words — המילים [sourceText] בשורה
  /// [lineNumber], במיקום [sourceOffset] (utf16 בשורה בלי HTML) או במופע
  /// [occurrenceIndex]. מיקום שאינו בספר או מילים שלא אותרו: [ArgumentError].
  Future<PersonalNote> setNoteLocation({
    required String bookId,
    required String bookContent,
    required String noteId,
    required PersonalNoteScope scope,
    int? lineNumber,
    int? endLineNumber,
    String? sourceText,
    int? sourceOffset,
    int? occurrenceIndex,
  }) async {
    final note = await _database.getNote(noteId);
    if (note == null) {
      throw StateError(NotesMessages.noteNoLongerExists);
    }
    if (note.bookId != bookId) {
      throw StateError(NotesMessages.noteMovedToDifferentBook);
    }
    final cleared = note.copyWith(
      clearAnchor: true,
      clearPdfAnchor: true,
      clearLastKnownLineNumber: true,
      clearEndLineNumber: true,
      updatedAt: DateTime.now(),
    );
    final PersonalNote updated;
    if (scope == PersonalNoteScope.book) {
      updated = cleared.copyWith(
        status: PersonalNoteStatus.book,
        clearLineNumber: true,
        clearDisplayTitle: true,
      );
    } else {
      final lines = splitBookContentIntoLines(bookContent);
      final line = lineNumber ?? 0;
      final last = endLineNumber ?? line;
      if (line < 1 ||
          line > lines.length ||
          last < line ||
          last > lines.length) {
        throw ArgumentError.value(lineNumber, 'lineNumber', 'outside the book');
      }
      final text = sourceText?.trim() ?? '';
      final words = scope == PersonalNoteScope.words;
      final paragraphs = AnchorParagraphs(lines);
      final anchor = words && text.isNotEmpty
          ? _uniqueWordAnchor(
              paragraphs,
              line - 1,
              selectedText: text,
              fromSource: occurrenceIndex == null,
              sourceSelectionOffset: sourceOffset,
              occurrenceIndex: occurrenceIndex,
            )
          : null;
      if (words && anchor == null) {
        throw ArgumentError('not found', 'sourceText');
      }
      final located = cleared.copyWith(
        status: PersonalNoteStatus.located,
        lineNumber: line,
        endLineNumber: !words && last > line ? last : null,
        displayTitle: anchor != null
            ? removeHebrewDiacritics(text)
            : extractDisplayTextFromLines(
                lines,
                line,
                excludeBookTitle: _bookTitle(bookId),
              ),
        anchorText: anchor?.text,
        anchorPrefix: anchor?.prefix,
        anchorSuffix: anchor?.suffix,
        anchorStart: anchor?.start,
        anchorEnd: anchor?.end,
      );
      updated = _withEvidence(located, paragraphs);
    }
    await _database.updateNote(updated);
    return updated;
  }

  /// כמו [_wordAnchor] בשורה [line] (מ-0) של [paragraphs], עם הקשר שמבדיל את
  /// המילים מפסקאות אחרות שפותחות באותה נוסחה; פסקה שחוזרת כולה נשמרת כולה.
  _WordAnchor? _uniqueWordAnchor(
    AnchorParagraphs paragraphs,
    int line, {
    required String selectedText,
    required bool fromSource,
    int? selectionColumn,
    int? sourceSelectionOffset,
    bool punctuationHidden = false,
    int? occurrenceIndex,
  }) {
    final rawLine = paragraphs.lines[line];
    for (var context = noteContextLength; ; context *= 2) {
      final anchor = _wordAnchor(
        rawLine,
        selectedText: selectedText,
        fromSource: fromSource,
        selectionColumn: selectionColumn,
        sourceSelectionOffset: sourceSelectionOffset,
        punctuationHidden: punctuationHidden,
        occurrenceIndex: occurrenceIndex,
        contextLength: context,
      );
      if (anchor == null || context >= rawLine.length) return anchor;
      final words = wordsQuery(anchor.text, anchor.prefix, anchor.suffix);
      if (words.needle.isEmpty ||
          paragraphs
              .linesFitting(
                words,
                context: words.contextLength,
                except: line,
              )
              .isEmpty) {
        return anchor;
      }
    }
  }

  /// העוגן של [selectedText] ב-[rawLine], או null כשלא אותר. [fromSource] —
  /// הטקסט ו-[sourceSelectionOffset] נלקחו מהשורה בלי HTML ולא מהתצוגה.
  _WordAnchor? _wordAnchor(
    String rawLine, {
    required String selectedText,
    required bool fromSource,
    int? selectionColumn,
    int? sourceSelectionOffset,
    bool punctuationHidden = false,
    int? occurrenceIndex,
    int contextLength = noteContextLength,
  }) {
    // תצוגה שהסתירה הערה מוטמעת או החליפה שם קודש: הבחירה אינה כתובה כך בשורה.
    if (!fromSource && occurrenceIndex == null) {
      final source = findPersonalNoteSourceSelection(
        rawLine: rawLine,
        selectedText: selectedText,
        punctuationHidden: punctuationHidden,
        startHint: selectionColumn,
      );
      if (source != null) {
        final anchor = _wordAnchor(
          rawLine,
          selectedText: source.text,
          fromSource: true,
          sourceSelectionOffset: source.offset,
          contextLength: contextLength,
        );
        if (anchor != null) return anchor;
      }
    }
    final computed = computeAnchorForSelection(
      rawLine: rawLine,
      selectedText: selectedText,
      selectionColumnHint: selectionColumn,
      sourceSelectionOffset: sourceSelectionOffset,
      sourceSelectionText: fromSource
          ? text_utils.stripHtmlIfNeeded(rawLine)
          : null,
      punctuationHidden: punctuationHidden,
      occurrenceIndex: occurrenceIndex,
      contextLength: contextLength,
    );
    if (computed == null) return null;
    final text = anchorTextOf(selectedText);
    final range = withAnchorEdges(
      rawLine,
      NoteAnchorRange(computed.start, computed.end),
      text,
    );
    return (
      text: text,
      prefix: computed.prefix,
      suffix: computed.suffix,
      start: range.start,
      end: range.end,
    );
  }

  /// האם הטקסט שאליו [note] מעוגנת נמצא בשורה [lineNumber] של [lines].
  bool noteTextMatchesLine(
    PersonalNote note,
    List<String> lines,
    int lineNumber,
    String bookId,
  ) {
    if (lineNumber < 1 || lineNumber > lines.length) return false;
    final line = lines[lineNumber - 1];
    if (note.isWordAnchored) return locateNoteWords(note, line) != null;
    final title = normalizeAnchorText(note.displayTitle ?? '');
    return title.isNotEmpty &&
        (lineContainsAnchorText(line, title) ||
            isLineTitle(note.displayTitle!, line, _bookTitle(bookId)));
  }

  // מילות הכותרת מוחרגות מתמצית השורה; סיומת המקור במפתח אינה חלק מהכותרת.
  static String _bookTitle(String bookId) =>
      parsePersonalNotesBookKey(bookId).title;

  String _generateId() {
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final randomPart = _random
        .nextInt(1 << 32)
        .toRadixString(16)
        .padLeft(8, '0');
    return 'pn_$timestamp$randomPart';
  }
}

/// המילים שנבחרו אינן בשורת הספר, ולכן ההערה לא נשמרה. המילים עצמן אינן
/// בשגיאה: היא יכולה להגיע לדוח תקלה, והספר יכול להיות פרטי.
class NoteWordsNotFoundError extends ArgumentError {
  NoteWordsNotFoundError({
    required this.lineNumber,
    required this.endLineNumber,
    this.wholeLines = false,
  }) : super('not found', 'selectedText');

  /// השורה שהבחירה התחילה בה; null כשטקסט הספר לא נקרא.
  final int? lineNumber;

  /// השורה האחרונה של בחירה שחוצה שורות.
  final int? endLineNumber;

  /// הבחירה היא השורות בשלמותן, ואין בה חלק של שורה שההערה תרחיב.
  final bool wholeLines;
}

typedef _WordAnchor = ({
  String text,
  String prefix,
  String suffix,
  int start,
  int end,
});
