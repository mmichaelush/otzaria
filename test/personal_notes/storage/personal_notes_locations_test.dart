import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/core/app_paths.dart';
import 'package:otzaria/personal_notes/models/personal_note.dart';
import 'package:otzaria/personal_notes/services/personal_notes_service.dart';
import 'package:otzaria/personal_notes/storage/personal_notes_database.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/settings/engine/settings_repository.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../test_helpers/memory_cache_provider.dart';

/// שמירת מיקום שחושב בטעינה: רק שדות המיקום, ורק להערה שלא השתנתה בינתיים,
/// גם כשהעריכה באה מחלון אחר (חיבור SQLite אחר).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const bookId = 'ספר';
  const line = 'לפני תחילת הלימוד מטרה בסוף הפרק הראשון';
  const book = 'פתיחה\n$line\nחתימה';
  const updated = 'הקדמה\nפתיחה\n$line\nחתימה';

  late Directory dataRoot;
  final db = PersonalNotesDatabase.instance;
  final service = PersonalNotesService();

  setUpAll(() async {
    await Settings.init(cacheProvider: MemoryCacheProvider());
  });

  setUp(() async {
    dataRoot = await Directory.systemTemp.createTemp('notes_locations_test_');
    AppPaths.debugOverrideDataRootPath(dataRoot.path);
    await db.close();
    await Settings.setValue(
      SettingsRepository.keyDatabasesPath,
      '${dataRoot.path}/databases',
    );
  });

  tearDown(() async {
    await db.close();
    AppPaths.debugOverrideDataRootPath(null);
    await Settings.setValue(SettingsRepository.keyDatabasesPath, '');
    try {
      await dataRoot.delete(recursive: true);
    } catch (_) {}
  });

  Future<PersonalNote> create({String? selected, int line = 2}) =>
      service.createNote(
        bookId: bookId,
        bookContent: book,
        lineNumber: line,
        content: 'תוכן',
        contentPlain: 'תוכן',
        contentFormat: PersonalNoteContentFormat.plain,
        tags: const ['עיון'],
        selectedText: selected,
        requireWordAnchor: selected != null,
      );

  /// טעינה שבמהלכה חלון אחר מריץ [sql].
  Future<List<PersonalNote>> loadWhile(String sql) => service.loadNotes(
    bookId: bookId,
    loadBookContent: () async => updated,
    sharesKey: () async {
      // אחרי שההערות נקראו והמיקום חושב, ולפני הכתיבה.
      final other = sqlite3.open(
        await AppPaths.resolveNotesDbPath('personal_notes.db'),
      );
      try {
        other.execute(sql);
      } finally {
        other.close();
      }
      return false;
    },
  );

  test('הראיות והמיקום נשמרים וחוזרים אחרי סגירת המסד', () async {
    final note = await create(selected: 'מטרה');
    expect(note.evidence, isNotNull);
    await db.close();
    expect(await db.getNote(note.id), note);

    final moved = (await service.loadNotes(
      bookId: bookId,
      bookContent: updated,
    )).single;
    expect(moved.lineNumber, 3);
    await db.close();
    expect(await db.getNote(note.id), moved);
    expect(moved.updatedAt, note.updatedAt);
    expect(moved.evidence, note.evidence);
  });

  test('תגיות ותוכן שנערכו בחלון אחר בזמן הטעינה אינם נדרסים', () async {
    final note = await create(selected: 'מטרה');
    final loaded = (await loadWhile(
      "UPDATE personal_notes SET tags = '[\"חדש\"]', content = 'נערך', "
      "updated_at = '2030-01-01T00:00:00.000Z'",
    )).single;
    expect(loaded.lineNumber, 3);
    expect(loaded.content, 'נערך');
    final stored = (await db.getNote(note.id))!;
    expect(stored, loaded);
    expect(stored.updatedAt, DateTime.utc(2030));
  });

  test('תיקון ידני של המיקום גובר על חיפוש שהתחיל לפניו', () async {
    final note = await create();
    final loaded = (await loadWhile(
      'UPDATE personal_notes SET line_number = 1, display_title = NULL, '
      'anchor_evidence = NULL',
    )).single;
    expect(loaded.lineNumber, 1);
    expect((await db.getNote(note.id))!.lineNumber, 1);
  });

  test('הערה שנמחקה בזמן הטעינה אינה נוצרת מחדש', () async {
    final note = await create(selected: 'מטרה');
    expect(await loadWhile('DELETE FROM personal_notes'), isEmpty);
    expect(await db.getNote(note.id), isNull);
  });

  test('טעינה חוזרת של אותו ספר אינה כותבת', () async {
    await create(selected: 'מטרה');
    await create();
    await service.loadNotes(bookId: bookId, bookContent: updated);
    final raw = await db.database;
    final before = raw.select('SELECT total_changes() AS n').first['n'];
    for (var i = 0; i < 3; i++) {
      await service.loadNotes(bookId: bookId, bookContent: updated);
    }
    expect(raw.select('SELECT total_changes() AS n').first['n'], before);
  });

  test(
    'כשכמה ספרים חולקים את המפתח, ספר אחד אינו משנה את הערות האחר',
    () async {
      final note = await create(selected: 'מטרה');
      final other = await service.loadNotes(
        bookId: bookId,
        bookContent: 'ספר אחר\nבאותו שם\nבתיקייה אחרת',
        sharesKey: () async => true,
      );
      expect(other.single.hasLocation, isFalse);
      expect(await db.getNote(note.id), note);
      final own = await service.loadNotes(
        bookId: bookId,
        bookContent: book,
        sharesKey: () async => true,
      );
      expect(own.single, note);
    },
  );

  test('מסד מגרסה קודמת מקבל את עמודת הראיות בלי לאבד הערות', () async {
    final note = await create(selected: 'מטרה');
    final path = await AppPaths.resolveNotesDbPath('personal_notes.db');
    await db.close();
    final raw = sqlite3.open(path);
    raw.execute('ALTER TABLE personal_notes DROP COLUMN anchor_evidence');
    raw.close();

    expect(await db.getNote(note.id), note.withoutEvidence());
    // נפתחה בספר שבו נכתבה, ולכן מקומה ודאי והראיות נשמרות.
    final seen = (await service.loadNotes(
      bookId: bookId,
      bookContent: book,
    )).single;
    expect(seen, note);
  });
}
