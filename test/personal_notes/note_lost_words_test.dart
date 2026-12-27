import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:otzaria/personal_notes/models/personal_note.dart';
import 'package:otzaria/personal_notes/services/personal_notes_service.dart';
import 'package:otzaria/personal_notes/storage/personal_notes_database.dart';
import 'package:otzaria/personal_notes/utils/note_text_utils.dart';

class _Db implements PersonalNotesDatabase {
  _Db([Iterable<PersonalNote> notes = const []]) {
    for (final note in notes) {
      this.notes[note.id] = note;
    }
  }

  final notes = <String, PersonalNote>{};
  int writes = 0;

  @override
  Future<List<PersonalNote>> loadNotes(String b) async => notes.values.toList();

  @override
  Future<void> insertNote(PersonalNote n) async => notes[n.id] = n;

  @override
  Future<void> batchUpdateNotes(List<PersonalNote> changed) async {
    writes += changed.length;
    for (final n in changed) {
      notes[n.id] = n;
    }
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

final _written = DateTime.utc(2026, 5, 1);

/// הערה ששמרה את [title] בלי עוגן, כמו שנשמרה כשהמילים לא אותרו.
PersonalNote _spread(
  String title, {
  int line = 1,
  PersonalNoteStatus status = PersonalNoteStatus.located,
}) {
  final located = status == PersonalNoteStatus.located;
  return PersonalNote(
    id: 'a',
    bookId: 'ספר',
    lineNumber: located ? line : null,
    lastKnownLineNumber: located ? null : line,
    displayTitle: title,
    status: status,
    content: 'תוכן ההערה',
    contentPlain: 'תוכן ההערה',
    contentFormat: PersonalNoteContentFormat.plain,
    tags: const ['תגית'],
    createdAt: _written,
    updatedAt: _written,
  );
}

Future<PersonalNote> _load(PersonalNote note, List<String> book) async =>
    (await PersonalNotesService(
      database: _Db([note]),
      random: Random(1),
    ).loadNotes(bookId: note.bookId, bookContent: book.join('\n'))).single;

/// מה שההערה כתבה: דבר מזה אינו משתנה בתיקון.
void _expectSameWriting(PersonalNote now, PersonalNote was) {
  expect(now.content, was.content);
  expect(now.contentPlain, was.contentPlain);
  expect(now.displayTitle, was.displayTitle);
  expect(now.tags, was.tags);
  expect(now.createdAt, was.createdAt);
  expect(now.updatedAt, was.updatedAt);
}

void main() {
  const line = 'אָמַר רַבָּא <b>הֲלָכָה</b> כְּאַבַּיֵי בְּיַעַל קַגַּם';

  test('מילה שכתובה פעם אחת בשורה: ההערה חוזרת אליה', () async {
    final was = _spread('הלכה');
    final now = await _load(was, [line]);
    expect(now.lineNumber, 1);
    expect(now.anchorText, 'הלכה');
    expect(
      line.substring(now.anchorStart!, now.anchorEnd),
      'הֲלָכָה',
    );
    expect(now.anchorPrefix, contains('אמר רבא'));
    expect(now.anchorSuffix, contains('כאביי'));
    _expectSameWriting(now, was);
  });

  test('התיקון נכתב פעם אחת, והטעינה הבאה אינה משנה דבר', () async {
    final db = _Db([_spread('הלכה')]);
    final service = PersonalNotesService(database: db, random: Random(1));
    await service.loadNotes(bookId: 'ספר', bookContent: line);
    expect(db.writes, 1);
    await service.loadNotes(bookId: 'ספר', bookContent: line);
    expect(db.writes, 1);
  });

  test('המילה כתובה פעמיים בשורה: בלי ניחוש, ההערה נשארת ברשימה', () async {
    const twice = 'אמר רבא הלכה כאביי ורב פפא אמר הלכה כרבא';
    final was = _spread('הלכה');
    final now = await _load(was, [twice]);
    expect(now.status, PersonalNoteStatus.missing);
    expect(now.isWordAnchored, isFalse);
    expect(now.lastKnownLineNumber, 1);
    _expectSameWriting(now, was);
    expect(await _load(now, [twice]), now);
    // הספר תוקן, והמילה נשארה פעם אחת.
    final later = await _load(now, ['אמר רבא הלכה כאביי ורב פפא אמר כרבא']);
    expect(later.lineNumber, 1);
    expect(later.anchorText, 'הלכה');
  });

  test('אותיות בתוך מילה אחרת אינן המילה', () async {
    final now = await _load(_spread('כל'), ['שנו חכמים כלי ישראל וכל אדם']);
    expect(now.isWordAnchored, isFalse);
  });

  test('שם קודש שהוצג מוחלף', () async {
    const raw = 'ברוך אתה יְהֹוָה אלהינו מלך העולם שהכל נהיה בדברו';
    for (final title in ["אתה ה' אלהינו", 'אתה יקוק אלהינו']) {
      final now = await _load(_spread(title), [raw]);
      expect(now.isWordAnchored, isTrue, reason: title);
      expect(
        raw.substring(now.anchorStart!, now.anchorEnd),
        'אתה יְהֹוָה אלהינו',
        reason: title,
      );
    }
    const twice = 'אתה יהוה אלהינו, אתה יהוה אלהינו ומלכנו לעולם ועד';
    expect(
      (await _load(_spread("אתה ה' אלהינו"), [twice])).status,
      PersonalNoteStatus.missing,
    );
  });

  group('קטע מפרש של כמה שורות', () {
    const passage = [
      'רש"י על הפסוק הראשון בפרשה זו',
      'פירוש המילה השנייה הוא אור גדול מאוד',
      'סוף דבר הכל נשמע את האלהים ירא',
    ];

    test('מקום יחיד בספר הוא המקום', () async {
      final now = await _load(_spread('אור גדול'), passage);
      expect(now.lineNumber, 2);
      expect(
        passage[1].substring(now.anchorStart!, now.anchorEnd),
        'אור גדול',
      );
    });

    test('מילה שכתובה בעוד מקום בספר אינה מנוחשת', () async {
      final now = await _load(_spread('אור'), [
        ...passage,
        for (var i = 0; i < 20; i++) 'שורה רחוקה מספר $i ועוד מילים רבות',
        'ויהי אור במקום רחוק מאוד בספר הזה',
      ]);
      expect(now.status, PersonalNoteStatus.missing);
      expect(now.lastKnownLineNumber, 1);
    });
  });

  group('הערה על השורה אינה משתנה', () {
    test('הכותרת היא תחילת השורה', () async {
      for (final raw in [line, 'פרק א', '<h2>משנה ברכות פרק ראשון</h2>']) {
        final note = _spread(extractDisplayTextFromLine(raw));
        expect(await _load(note, [raw, 'שורה', raw]), note, reason: raw);
      }
    });

    test('הטקסט שלפני הכותרת או אחריה השתנה', () async {
      const was = 'מאימתי קורין את שמע בערבית משעה שהכהנים נכנסים';
      final note = _spread(extractDisplayTextFromLine(was));
      for (final now in ['(א) $was', '<b>משנה</b> $was', '$was לאכול']) {
        expect(await _load(note, [now]), note, reason: now);
      }
    });

    test('כותרת קצרה שחוזרת, והשורה שלה זזה', () async {
      final note = _spread('משנה א', line: 2);
      final now = await _load(note, [
        'ברכות פרק ראשון',
        'הקדמה שנוספה',
        'משנה א',
        'מאימתי קורין',
        'משנה ב',
        'ברכות פרק שני',
        'משנה א',
      ]);
      expect(now.isWordAnchored, isFalse);
      expect(now.lineNumber, 3);
    });

    test('הערה על כמה שורות ועל הספר', () async {
      final range = _spread('הלכה').copyWith(endLineNumber: 2);
      expect((await _load(range, [line, line])).isWordAnchored, isFalse);
      final book = _spread('הלכה').copyWith(
        status: PersonalNoteStatus.book,
        clearLineNumber: true,
      );
      expect(await _load(book, [line]), book);
    });
  });

  test('אקראי: ההערה חוזרת בדיוק למילים שנבחרו, או מחכה למיקום', () async {
    final random = Random(7);
    const words = [
      'אמר',
      'רבא',
      'הלכה',
      'כאביי',
      'תנו',
      'רבנן',
      'מצוה',
      'מעשה',
      'ברכות',
      'שבת',
      'פסח',
      'סוכה',
      'כל',
      'כלי',
    ];
    var restored = 0, waiting = 0;
    for (var round = 0; round < 1500; round++) {
      final book = [
        for (var i = 0; i < 12; i++)
          [
            for (var w = 0; w < 4 + random.nextInt(8); w++)
              words[random.nextInt(words.length)],
            'סימן$i',
          ].join(' '),
      ];
      final at = random.nextInt(book.length);
      final source = book[at].split(' ');
      final from = random.nextInt(source.length);
      final count = 1 + random.nextInt(min(3, source.length - from));
      final start = source.take(from).fold(0, (n, w) => n + w.length + 1);
      final title = source.skip(from).take(count).join(' ');
      if (title == extractDisplayTextFromLine(book[at])) continue;
      final was = _spread(title, line: at + 1);
      final now = await _load(was, book);
      _expectSameWriting(now, was);
      if (now.isWordAnchored) {
        restored++;
        expect(now.lineNumber, at + 1);
        expect(now.anchorStart, start, reason: '$title | ${book[at]}');
        expect(now.anchorEnd, start + title.length);
      } else if (now.status == PersonalNoteStatus.missing) {
        waiting++;
        final whole = RegExp('(?<= )(?=$title )');
        expect(
          whole.allMatches(' ${book[at]} '),
          hasLength(greaterThan(1)),
          reason: '$title | ${book[at]}',
        );
      } else {
        // תחילתה של שורה סמוכה: אולי הערה על השורה ההיא.
        expect(book.map(extractDisplayTextFromLine), contains(title));
      }
    }
    expect(restored, greaterThan(800));
    expect(waiting, greaterThan(50));
  });
}
