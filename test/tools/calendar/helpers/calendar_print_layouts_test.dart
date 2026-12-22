import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosher_dart/kosher_dart.dart';
import 'package:otzaria/printing/pdf_export_cancellation.dart';
import 'package:otzaria/printing/print_layout_queue.dart';
import 'package:otzaria/settings/engine/app_settings_store.dart';
import 'package:otzaria/tools/calendar/bloc/calendar_cubit.dart';
import 'package:otzaria/tools/calendar/helpers/calendar_print_helpers.dart';
import 'package:otzaria/tools/calendar/helpers/calendar_print_marks.dart';
import 'package:otzaria/tools/calendar/helpers/calendar_print_options.dart';
import 'package:otzaria/tools/calendar/helpers/zmanim_helpers.dart';
import 'package:otzaria/utils/calendar_days.dart';
import 'package:pdf/pdf.dart';
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:timezone/data/latest_all.dart' as tz;

import '../../../test_helpers/memory_cache_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  final originalModulePath = rx.Pdfrx.pdfiumModulePath;
  late Directory directory;

  setUpAll(() async {
    tz.initializeTimeZones();
    await Settings.init(cacheProvider: MemoryCacheProvider());
    directory = Directory.systemTemp.createTempSync('calendar-layouts-pdf-');
    final moduleName = Platform.isWindows
        ? 'pdfium.dll'
        : Platform.isMacOS
        ? 'libpdfium_dart.dylib'
        : 'libpdfium.so';
    rx.Pdfrx.pdfiumModulePath = File(
      'build/native_assets/${Platform.operatingSystem}/$moduleName',
    ).absolute.path;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => directory.path);
    await rx.pdfrxFlutterInitialize();
  });

  tearDownAll(() async {
    rx.Pdfrx.pdfiumModulePath = originalModulePath;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await directory.delete(recursive: true);
  });

  final date = DateTime(2026, 9, 16);

  CustomEvent event(String title, DateTime day, {int? color}) {
    final jd = JewishDate.fromDateTime(day);
    return CustomEvent(
      id: title,
      title: title,
      description: '',
      createdAt: day,
      baseGregorianDate: day,
      baseJewishYear: jd.getJewishYear(),
      baseJewishMonth: jd.getJewishMonth(),
      baseJewishDay: jd.getJewishDayOfMonth(),
      recurrenceType: RecurrenceType.none,
      colorIndex: color,
    );
  }

  CalendarState stateFor(
    CalendarView view, {
    CalendarType type = CalendarType.combined,
  }) {
    final jd = JewishDate.fromDateTime(date);
    return CalendarState.initial().copyWith(
      calendarView: view,
      calendarType: type,
      currentGregorianDate: date,
      selectedGregorianDate: date,
      currentJewishDate: jd,
      selectedJewishDate: jd,
      events: [event('פגישת צוות', date, color: 6)],
    );
  }

  Future<({int pages, String text})> render(
    CalendarState state, {
    CalendarPrintView? view,
    bool includeEvents = true,
    int count = 1,
    PdfPageFormat format = PdfPageFormat.a4,
    Set<String> zmanim = const {},
  }) async {
    final document = await rx.PdfDocument.openData(
      await createCalendarPdf(
        state,
        format,
        count: count,
        view: view,
        includeEvents: includeEvents,
        printedZmanim: zmanim,
      ),
      sourceName: 'calendar-layouts.pdf',
    );
    addTearDown(document.dispose);
    final buffer = StringBuffer();
    for (final page in document.pages) {
      buffer.writeln((await page.loadText())!.fullText);
    }
    return (pages: document.pages.length, text: buffer.toString());
  }

  group('בחירת תצוגה להדפסה', () {
    test('הדפסת יום מתוך לוח שבועי: עמוד אחד לכל יום', () async {
      final result = await render(
        stateFor(CalendarView.week),
        view: CalendarPrintView.day,
        count: 3,
      );
      expect(result.pages, 3);
      expect(result.text, contains('רביעי'));
    });

    test('הדפסת חודש מתוך לוח יומי: כל ימות החודש בעמוד אחד', () async {
      final result = await render(
        stateFor(CalendarView.day),
        view: CalendarPrintView.month,
      );
      expect(result.pages, 1);
      expect(result.text, contains('תשרי'));
      expect(result.text, contains('ראש השנה'));
    });

    test('בלי תצוגה מפורשת מודפסת התצוגה של הלוח', () async {
      final result = await render(stateFor(CalendarView.day), count: 2);
      expect(result.pages, 2);
    });
  });

  group('עוגן תקופת ההדפסה', () {
    final selected = DateTime(2030, 2, 15);

    test('הדפסת חודש מתוך לוח יומי משתמשת בחודש של היום המוצג', () async {
      final state = stateFor(CalendarView.day, type: CalendarType.gregorian)
          .copyWith(
            selectedGregorianDate: selected,
            selectedJewishDate: JewishDate.fromDateTime(selected),
          );
      final result = await render(state, view: CalendarPrintView.month);

      expect(result.text, contains('פברואר 2030'));
      expect(result.text, isNot(contains('ספטמבר 2026')));
    });

    test('הדפסת שנה מתוך לוח שבועי חוצה את גבול השנה', () async {
      final state = stateFor(CalendarView.week, type: CalendarType.gregorian)
          .copyWith(
            selectedGregorianDate: selected,
            selectedJewishDate: JewishDate.fromDateTime(selected),
          );
      final result = await render(state, view: CalendarPrintView.year);

      expect(result.text, contains('2030'));
      expect(result.text, isNot(contains('2026')));
    });

    test('שנה עברית מתוך לוח יומי כוללת את שני האדרים בשנה מעוברת', () async {
      final selected = JewishDate()..setJewishDate(5790, 13, 12);
      final state = stateFor(CalendarView.day).copyWith(
        selectedGregorianDate: selected.getGregorianCalendar(),
        selectedJewishDate: selected,
      );
      final result = await render(state, view: CalendarPrintView.year);

      expect(result.text, contains('2029–2030'));
      expect(result.text, contains('אדר א׳'));
      expect(result.text, contains('אדר ב׳'));
    });
  });

  test('סגירת מסך ההדפסה מבטלת יצירה שממתינה בתור', () async {
    final unblock = Completer<void>();
    final blockingJob = PrintLayoutQueue.run(
      () => unblock.future,
      isCancelled: () => false,
    );

    final cancellation = PdfExportCancellationToken();
    final result = createCalendarPdf(
      stateFor(CalendarView.month),
      PdfPageFormat.a4,
      view: CalendarPrintView.year,
      cancellation: cancellation,
    );
    final cancelled = expectLater(
      result,
      throwsA(isA<PdfExportCancelledException>()),
    );
    cancellation.dispose();
    unblock.complete();

    await blockingJob;
    await cancelled;
    expect(PrintLayoutQueue.idle, isNull);
  });

  group('הדפסת שנה', () {
    test('שנה עברית: עמוד לכל שנה, כל החודשים, בלי זמני יום', () async {
      final result = await render(
        stateFor(CalendarView.month),
        view: CalendarPrintView.year,
        count: 2,
      );
      expect(result.pages, 2);
      for (final month in ['תשרי', 'חשון', 'כסלו', 'ניסן', 'אלול']) {
        expect(result.text, contains(month));
      }
      expect(RegExp(r'\d{1,2}:\d{2}').hasMatch(result.text), isFalse);
    });

    test('שנה לועזית: שנים עשר חודשים לועזיים', () async {
      final result = await render(
        stateFor(CalendarView.month, type: CalendarType.gregorian),
        view: CalendarPrintView.year,
      );
      expect(result.pages, 1);
      expect(result.text, contains('ינואר'));
      expect(result.text, contains('דצמבר'));
      expect(result.text, contains('2026'));
    });

    for (final entry in {
      'A4 לאורך': PdfPageFormat.a4,
      'A4 לרוחב': PdfPageFormat.a4.landscape,
      'A5 לאורך': PdfPageFormat.a5,
      'A5 לרוחב': PdfPageFormat.a5.landscape,
    }.entries) {
      test(
        'שנה לועזית ב-${entry.key}: מודפס מספר לכל אחד מימות השנה',
        () async {
          final result = await render(
            stateFor(CalendarView.month, type: CalendarType.gregorian),
            view: CalendarPrintView.year,
            format: entry.value,
          );
          final numbers = RegExp(
            r'(?<!\d)\d{1,2}(?!\d)',
          ).allMatches(result.text).length;
          // 365 ימים; ייתכנו עוד מספרים שאינם ימים.
          expect(numbers, greaterThanOrEqualTo(365));
        },
      );
    }

    test('בעמוד לרוחב השנה נכנסת בעמוד אחד', () async {
      final result = await render(
        stateFor(CalendarView.month),
        view: CalendarPrintView.year,
        format: PdfPageFormat.a4.landscape,
      );
      expect(result.pages, 1);
    });
  });

  group('הדפסת אירועים', () {
    for (final view in CalendarPrintView.values) {
      test('${view.name}: אירוע אישי מודפס כשהמתג דלוק ולא כשכבוי', () async {
        final state = stateFor(CalendarView.month);
        final on = await render(state, view: view);
        final off = await render(state, view: view, includeEvents: false);
        if (view != CalendarPrintView.year) {
          expect(on.text, contains('פגישת צוות'));
        }
        expect(off.text, isNot(contains('פגישת צוות')));
      });
    }

    test('חגים ופרשיות מודפסים גם בלי אירועים אישיים', () async {
      final result = await render(
        stateFor(CalendarView.month),
        includeEvents: false,
      );
      expect(result.text, contains('ראש השנה'));
      expect(result.text, contains('האזינו'));
    });
  });

  group('סימוני החגים', () {
    test('ראש השנה הוא חג, צום גדליה הוא תענית', () {
      final roshHashana = printMarksForDate(
        DateTime(2026, 9, 12),
        inIsrael: true,
      );
      expect(roshHashana.map((m) => m.kind), contains(PrintMarkKind.yomTov));
      final gedaliah = printMarksForDate(DateTime(2026, 9, 14), inIsrael: true);
      expect(strongestMarkKind(gedaliah), PrintMarkKind.fast);
    });

    test('יום טוב שני נבדל מחול המועד לפי העיר', () {
      final date = (JewishDate()..setJewishDate(5787, JewishDate.NISSAN, 16))
          .getGregorianCalendar();

      expect(
        strongestMarkKind(printMarksForDate(date, inIsrael: true)),
        PrintMarkKind.cholHamoed,
      );
      expect(
        strongestMarkKind(printMarksForDate(date, inIsrael: false)),
        PrintMarkKind.yomTov,
      );
    });

    test('בשבת יש פרשה שאינה צובעת את היום', () {
      final marks = printMarksForDate(DateTime(2026, 9, 19), inIsrael: true);
      expect(marks.map((m) => m.kind), contains(PrintMarkKind.parsha));
      expect(strongestMarkKind(marks), isNull);
    });

    test('יום חול רגיל בלי סימונים', () {
      expect(printMarksForDate(DateTime(2026, 9, 16), inIsrael: true), isEmpty);
    });
  });

  group('תקרות וברירות מחדל לפי תצוגת הדפסה', () {
    test('בשנה אין זמנים', () {
      expect(CalendarPrintView.year.maxZmanim, 0);
      expect(CalendarPrintView.year.defaultZmanim({'sunrise'}), isEmpty);
    });

    test('תצוגות אחרות מתיישרות עם תצוגת הלוח', () {
      expect(CalendarPrintView.month.maxZmanim, 3);
      expect(CalendarPrintView.week.maxZmanim, 14);
      expect(CalendarPrintView.day.maxZmanim, isNull);
      expect(CalendarPrintView.day.defaultZmanim({'chatzos'}), {'chatzos'});
    });
  });
  // #7655: ב-A5 לרוחב עם 14 זמנים נבחרים הודפסו רק 81 מתוך 98 שעות.
  group('הדפסת שבוע: כל מה שנבחר נכנס לעמוד', () {
    // 13 הזמנים בעלי השמות הארוכים ביותר, וזמן של יום שישי בלבד.
    final ids = {
      ...([
            for (final def in kZmanimRegistry)
              if (def.isRelevant == null) def,
          ]..sort((a, b) => b.fullName.length.compareTo(a.fullName.length)))
          .take(13)
          .map((def) => def.id),
      'fridayRegularMeal',
    };
    final time = RegExp(r'\d{1,2}:\d{2}');

    CalendarState weekWithEvents(int count) {
      final state = stateFor(CalendarView.week);
      return state.copyWith(
        events: [
          for (var i = 0; i < count; i++) event('אירוע $i', date, color: i % 8),
        ],
      );
    }

    int expectedTimes(CalendarState state) {
      final start = addCalendarDays(date, -(date.weekday % 7));
      var total = 0;
      for (var i = 0; i < 7; i++) {
        total += calendarPrintedZmanimFor(
          state,
          addCalendarDays(start, i),
          ids,
        ).length;
      }
      return total;
    }

    test('נבחרו 14 זמנים, כמו התקרה של השבוע', () {
      expect(ids, hasLength(CalendarPrintView.week.maxZmanim));
    });

    for (final (name, format) in [
      ('A5 לרוחב', PdfPageFormat.a5.landscape),
      ('A5', PdfPageFormat.a5),
      ('A4 לרוחב', PdfPageFormat.a4.landscape),
      ('A4', PdfPageFormat.a4),
      ('Letter לרוחב', PdfPageFormat.letter.landscape),
    ]) {
      test('$name: כל השעות של השבוע מודפסות בעמוד אחד', () async {
        final state = weekWithEvents(4);
        final expected = expectedTimes(state);
        expect(expected, greaterThan(90));
        final result = await render(
          state,
          view: CalendarPrintView.week,
          format: format,
          zmanim: ids,
        );
        expect(result.pages, 1);
        expect(time.allMatches(result.text).length, expected);
        for (var i = 0; i < 4; i++) {
          expect(result.text, contains('אירוע $i'));
        }
      });
    }

    test('אירועים שאין להם מקום מסוכמים ב-"+N" ולא נעלמים', () async {
      const count = 60;
      final state = stateFor(CalendarView.week);
      final result = await render(
        state.copyWith(
          events: [
            // שתי ספרות, כדי ש-'אירוע 01' לא יימצא בתוך 'אירוע 010'.
            for (var i = 0; i < count; i++)
              event('אירוע ${'$i'.padLeft(2, '0')}', date),
          ],
        ),
        view: CalendarPrintView.week,
        format: PdfPageFormat.a5.landscape,
        zmanim: ids,
      );
      final shown = [
        for (var i = 0; i < count; i++)
          if (result.text.contains('אירוע ${'$i'.padLeft(2, '0')}')) i,
      ];
      expect(shown, isNotEmpty);
      expect(shown, List.generate(shown.length, (i) => i));
      expect(shown.length, lessThan(count));
      expect(result.text, contains('+${count - shown.length}'));
    });

    test('בלי בחירה: זריחה ושקיעה בכל יום', () async {
      final document = await rx.PdfDocument.openData(
        await createCalendarPdf(
          stateFor(CalendarView.week),
          PdfPageFormat.a5.landscape,
          view: CalendarPrintView.week,
        ),
        sourceName: 'calendar-week-default.pdf',
      );
      addTearDown(document.dispose);
      final text = (await document.pages.single.loadText())!.fullText;
      expect(text, contains('זריחה'));
      expect(text, contains('שקיעה'));
      expect(time.allMatches(text).length, 14);
    });
  });

  group('סדר שורות הזמנים בשבוע', () {
    test('שם שמופיע רק בחלק מהימים נכנס אחרי השם שקדם לו', () {
      expect(
        weekZmanRows([
          [('א', '1'), ('ג', '3')],
          [('א', '1'), ('ב', '2'), ('ג', '3')],
          [('ג', '3'), ('ד', '4')],
        ]),
        ['א', 'ב', 'ג', 'ד'],
      );
    });
  });
  // כותרת אירוע ארוכה הודפסה בשתי שורות בלי המילה האחרונה ובלי סימן חיתוך.
  group('כותרת אירוע ארוכה', () {
    const longTitle = 'ברית מילה אצל משפחת כהן';
    // pdfium מחלץ את "…" כשלוש נקודות.
    final ellipsis = RegExp(r'…|\.\.\.');
    // ארוכה מכדי להיכנס גם בהקטנה המרבית של עמוד השבוע.
    final veryLong = List.filled(1000, 'מילה').join(' ');

    CalendarState withEvents(List<String> titles) =>
        stateFor(CalendarView.week).copyWith(
          events: [for (final title in titles) event(title, date)],
        );

    for (final (name, format) in [
      ('A5 לרוחב', PdfPageFormat.a5.landscape),
      ('A4', PdfPageFormat.a4),
    ]) {
      test('$name: בשבוע הכותרת מודפסת במלואה כשיש מקום', () async {
        final result = await render(
          withEvents([longTitle, 'פגישה', 'שיעור']),
          view: CalendarPrintView.week,
          format: format,
          zmanim: const {'sunrise', 'sunset'},
        );
        expect(result.text, contains('כהן'));
        expect(result.text, isNot(contains(ellipsis)));
      });
    }

    test('בחודש ובשבוע כותרת שאין לה מקום מסתיימת ב-"…"', () async {
      for (final view in [CalendarPrintView.month, CalendarPrintView.week]) {
        final result = await render(
          withEvents([veryLong]),
          view: view,
          format: PdfPageFormat.a5.landscape,
        );
        expect(result.text, contains(ellipsis), reason: view.name);
      }
    });

    test('ביום כותרת ארוכה משתי שורות מסתיימת ב-"…"', () async {
      final result = await render(
        withEvents([List.filled(80, 'מילה').join(' ')]),
        view: CalendarPrintView.day,
      );
      expect(result.text, contains(ellipsis));
    });
  });
}
