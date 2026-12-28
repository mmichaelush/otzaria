import 'dart:math';

import 'package:otzaria/book_common/text_anchor/anchor_matcher.dart';
import 'package:otzaria/book_common/text_anchor/anchor_paragraphs.dart';
import 'package:otzaria/core/messages/notes_messages.dart';
import 'package:otzaria/personal_notes/models/notes_book_text.dart';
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

  /// טוען את הטקסט דרך [loadBook] רק ליישוב הערות טקסט; בהיעדרו משתמש
  /// ב-[bookContent]. הערות על הספר כולו ועוגני PDF אינם דורשים תוכן.
  /// [sharesKey] — כמה ספרים חולקים את [bookId]: רק הערה שנשמרה בספר הזה
  /// ([NotesBookText.source]) ממוקמת בו, ועל האחרות לא נכתב דבר.
  Future<List<PersonalNote>> loadNotes({
    required String bookId,
    String bookContent = '',
    Future<NotesBookText> Function()? loadBook,
    Future<bool> Function()? sharesKey,
  }) async {
    var notes = await _database.loadNotes(bookId);
    if (!notes.any((note) => note.isInText)) return notes;
    // הטקסט לפני ההערות: ייבוא שומר אותן לפני פרסום ההתראות.
    Future<NotesBookText> load() async =>
        await loadBook?.call() ?? NotesBookText(bookContent);
    var text = await load();
    var located = const <PersonalNote>[];
    // הערה שנערכה בחלון אחר בזמן החישוב אינה נדרסת, וספר שהוחלף אינו מפרסם את
    // מה שחושב מולו: שניהם מחושבים שוב.
    for (var round = 0; round < _saveRounds; round++) {
      final shared = await sharesKey?.call() ?? false;
      if (round > 0 || loadBook != null) {
        notes = await _database.loadNotes(bookId);
      }
      final reason = text.missing;
      if (reason != null) {
        return sortPersonalNotes([
          for (final note in notes)
            note.isInText ? note.withhold(reason) : note,
        ]);
      }
      final locator = _locator(
        splitBookContentIntoLines(text.content),
        bookId,
      );
      final placed = [
        for (final note in notes)
          _place(locator, note, text: text, shared: shared),
      ];
      if (!(await text.isCurrent?.call() ?? true)) {
        text = await load();
        continue;
      }
      located = placed;
      final changed = [
        for (final (i, note) in notes.indexed)
          if (placed[i] != note && placed[i].withheld == null)
            (was: note, now: placed[i]),
      ];
      if (changed.isEmpty ||
          (await _database.updateNoteLocations(changed)).isEmpty) {
        return sortPersonalNotes(located);
      }
    }
    // הספר משתנה בלי הפסק: אין מקום שאומת.
    return sortPersonalNotes(
      located.isNotEmpty
          ? located
          : [
              for (final note in notes)
                note.isInText ? note.withhold(NoteWithheld.loadFailed) : note,
            ],
    );
  }

  static const int _saveRounds = 3;

  PersonalNote _place(
    NoteLocator locator,
    PersonalNote note, {
    required NotesBookText text,
    required bool shared,
  }) {
    if (!note.isInText) return note;
    final source = note.evidence?.source ?? '';
    if (shared && (source.isEmpty || source != text.source)) {
      return note.withhold(NoteWithheld.sharedBookKey);
    }
    final now = _locate(locator, note, text.content);
    final evidence = now.evidence;
    // הספר היחיד במפתח הזה הוא הספר שלה, גם אם יתווסף אחר בשמו.
    return now.hasLocation && evidence != null && source.isEmpty
        ? now.copyWith(evidence: evidence.of(text.source))
        : now;
  }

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
    String source = '',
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
      source: source,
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
    String source = '',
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
    if (endLineNumber != null && lines.isNotEmpty && pdfAnchor == null) {
      RangeError.checkValueInInterval(
        endLineNumber,
        lineNumber,
        lines.length,
        'endLineNumber',
      );
    }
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
    var lastLine = canSpan ? endLineNumber : null;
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
      source: source,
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

  /// [note] עם הראיות לשורות שלה ב-[paragraphs], טקסט הספר [source].
  PersonalNote _withEvidence(
    PersonalNote note,
    AnchorParagraphs paragraphs,
    String source,
  ) =>
      !note.hasLocation ||
          note.pdfAnchor != null ||
          note.lastLineNumber! > paragraphs.length
      ? note
      : note.copyWith(
          evidence: NoteLocator(
            paragraphs,
            bookTitle: _bookTitle(note.bookId),
          ).evidenceFor(note).of(source),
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
    String source = '',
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
    if (paragraphs != null) {
      newNote = _withEvidence(newNote, paragraphs, source);
    }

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

  /// עריכת התוכן בלבד, בלי לשנות את המיקום: אישור הסגירה אינו תלוי בטקסט הספר
  /// וברענון יתר ההערות, ומיקום שנקבע בינתיים בחלון אחר נשאר.
  Future<PersonalNote> persistNote({
    required String bookId,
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
    // רק מה שנערך: גוף שנשמר עם רווחים בסופו נשאר כשמשתנות התגיות בלבד.
    String? changed(String? now, String was) =>
        now == was ? null : now?.trimRight();
    final edited = note.copyWith(
      content: changed(content, note.content),
      contentPlain: changed(contentPlain, note.contentPlain),
      contentFormat: contentFormat,
      tags: tags,
    );
    // פתיחה ושמירה ללא שינוי אינן עריכה ואינן משנות את מועד העדכון.
    if (edited == note && tags != null) return note;
    final updated = edited.copyWith(
      updatedAt: edited == note ? null : DateTime.now(),
    );
    await _database.updateNoteContent(updated);
    return updated;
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
    String source = '',
  }) async {
    await moveNote(
      bookId: bookId,
      bookContent: bookContent,
      noteId: noteId,
      lineNumber: lineNumber,
      pdfAnchor: pdfAnchor,
      source: source,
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
    String source = '',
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
    final updatedNote = _withEvidence(moved, AnchorParagraphs(lines), source);

    await _database.updateNotePlace(updatedNote);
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
    String source = '',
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
      updated = _withEvidence(located, paragraphs, source);
    }
    await _database.updateNotePlace(updated);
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
      final text = paragraphs.letters(line);
      final here = anchorCandidates(
        text,
        words,
      ).where((c) => anchorHasContext(words, c));
      if (words.needle.isEmpty ||
          here.length < 2 &&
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
