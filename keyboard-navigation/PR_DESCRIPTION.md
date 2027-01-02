# מה השינוי?

סבב רוחבי על קיצורי המקשים והניווט במקלדת. חלק מהקיצורים לא פעלו בתצוגה מפוצלת ובכלים, הפוקוס נשאר לפעמים ברכיב שלא רואים, ו־Enter ו־Escape התנהגו אחרת מחלון לחלון. מי שעובד בעכבר או במגע לא אמור להרגיש הבדל.

- **תצוגה מפוצלת:** קיצורי הספר (חלונית ניווט, מפרשים, קטע, פרק, PDF וקיצורים דינמיים) פועלים על הספר הפעיל. לפני כן הם לא עשו כלום.
- **פוקוס:** Tab לא נעצר בחלונית סגורה, בלשונית מוסתרת או בכפתור שקוף. סגירת חלונית מחזירה את המקלדת לספר, וכרטיסיות החיפוש מקבלות את המקלדת במעבר אליהן.
- **דפדוף:** Page Up, ‏Page Down, ‏Home ו־End פועלים בהגדרות, בתוצאות החיפוש, בחלוניות, בכלים ובדיאלוגים ארוכים, גם כשהסמן בשדה חיפוש, ומיד בכניסה למסך. ברשימות עם סימון הדפדוף מזיז את הסימון.
- **קיצורים שהמשתמש הגדיר:** רשימות, לוח השנה, איתור, הערות, שמור וזכור ומדות כבר לא בולעים Alt+חץ, Ctrl+רווח ודומיהם. הדפסה בעמוד הגמרא ו־Ctrl+F בספר פועלים לפי ההגדרות. ב־Windows וב־Linux קיצור עם Alt ואות פועל גם כשהסמן בשדה חיפוש.
- **Mac ו־iPad:** קיצורי לוח השנה, שמור וזכור ותיקון קוראים פועלים עם Cmd, כמו שמוצג בהגדרות. Control פיזי כבר לא מפעיל אותם.
- **רשימות:** חיצים, Home/End, דפדוף ו־Enter בתוצאות החיפוש החכם; חיצים ו־Enter מתוך שדה החיפוש בדיאלוגי בחירה; Tab ומקש התפריט מגיעים לשורה המסומנת בהיסטוריה, בסימניות, בספרייה ובחיפוש כרטיסיות.
- **דיאלוגים:** רק Enter בלי מקש צירוף מאשר, ולא באמצע הרכבת טקסט או כשמחזיקים אותו מהמסך הקודם. Enter ו-Escape פועלים גם כשאין רכיב ממוקד. חלונות מידע ארוכים נגללים מהמקלדת.
- **Escape סוגר שכבה אחת:** תצוגת קישור, גלילה אוטומטית, סיור ותפריט נסגרים לפני מה שמתחתם. מעבר כרטיסייה כשתיאור צף פתוח כבר לא משבית את Escape בכל התוכנה.
- **כלים:** חזרה לכרטיסיית כלי ממקדת את מה שהיה ממוקד בה, וקיצורי הכלי פועלים בלי לחיצה.
- **תפריטים:** החץ הראשון נוחת על הפריט הנבחר, Home/End על הקצוות, וחץ למטה נכנס לרשימה משדה החיפוש.
- **PDF:** הדפסה, סימניה, הערה והעתקת קישור פועלות גם כשהסמן בחלונית. Home ו־End מגיעים לתחילת הספר ולסופו, Escape סוגר את שדה מספר הדף, וחץ מוחזק נעצר כשהמיקוד עובר.
- **תוסף במסך מלא:** Escape שהדף השתמש בו, למשל לסגירת תפריט, כבר לא יוצא גם ממסך מלא.

## קישור לבעיה

Fixes #8257

Refs #8442, #7878: הסיבה שנמצאה בקוד תוקנה ונבדקה בבדיקות. ב־#8442 הדיווח הוא על Windows, ולא נבדק שם.

## הצהרות התורם

- [ ] אני מאשר שה-PR שלי עומד ב[תנאי התרומה המפורטים ב-README](https://github.com/Otzaria/otzaria/blob/dev/README.md#תנאי-תרומה-חובה-לקריאה)
- [ ] פיצ'ר חדש? — התייעצתי לפני כן (בפורום או ב-issue)
- [ ] שינוי UI? — צירפתי צילומי מסך לפני/אחרי בסוף התיאור
- [ ] הרצתי `flutter analyze` על הקוד ואין שגיאות

## צילומי מסך

| לפני | אחרי |
|------|------|
| תצוגה מפוצלת, Ctrl+Shift+L: לא קורה כלום<br><img width="480" src="https://raw.githubusercontent.com/mmichaelush/otzaria/a8f66f1a56b4a7c1ac0b0abf858d0eec0ae13385/keyboard-navigation/1-split-nav-pane-before.png"> | חלונית הניווט נפתחת בספר הפעיל<br><img width="480" src="https://raw.githubusercontent.com/mmichaelush/otzaria/a8f66f1a56b4a7c1ac0b0abf858d0eec0ae13385/keyboard-navigation/1-split-nav-pane-after.png"> |
| הגדרות, פתיחה ראשונה ו־Page Down: הדף לא זז<br><img width="480" src="https://raw.githubusercontent.com/mmichaelush/otzaria/a8f66f1a56b4a7c1ac0b0abf858d0eec0ae13385/keyboard-navigation/7-settings-page-down-before.png"> | הדף נגלל<br><img width="480" src="https://raw.githubusercontent.com/mmichaelush/otzaria/a8f66f1a56b4a7c1ac0b0abf858d0eec0ae13385/keyboard-navigation/7-settings-page-down-after.png"> |
| PDF, ‏Ctrl+P כשהסמן בחלונית הניווט: לא קורה כלום<br><img width="480" src="https://raw.githubusercontent.com/mmichaelush/otzaria/a8f66f1a56b4a7c1ac0b0abf858d0eec0ae13385/keyboard-navigation/8-pdf-print-from-pane-before.png"> | חלון ההדפסה נפתח<br><img width="480" src="https://raw.githubusercontent.com/mmichaelush/otzaria/a8f66f1a56b4a7c1ac0b0abf858d0eec0ae13385/keyboard-navigation/8-pdf-print-from-pane-after.png"> |
| היסטוריה, Page Down: הסימון לא זז<br><img width="480" src="https://raw.githubusercontent.com/mmichaelush/otzaria/a8f66f1a56b4a7c1ac0b0abf858d0eec0ae13385/keyboard-navigation/9-history-page-down-before.png"> | הסימון יורד עמוד<br><img width="480" src="https://raw.githubusercontent.com/mmichaelush/otzaria/a8f66f1a56b4a7c1ac0b0abf858d0eec0ae13385/keyboard-navigation/9-history-page-down-after.png"> |
| תפריט הגופנים: החיצים לא נכנסים לרשימה<br><img width="480" src="https://raw.githubusercontent.com/mmichaelush/otzaria/a8f66f1a56b4a7c1ac0b0abf858d0eec0ae13385/keyboard-navigation/4-font-menu-arrows-before.png"> | החיצים ממשיכים מהגופן הנבחר<br><img width="480" src="https://raw.githubusercontent.com/mmichaelush/otzaria/a8f66f1a56b4a7c1ac0b0abf858d0eec0ae13385/keyboard-navigation/4-font-menu-arrows-after.png"> |
| תוסף במסך מלא: Escape סוגר את התפריט שלו וגם יוצא ממסך מלא<br><img width="480" src="https://raw.githubusercontent.com/mmichaelush/otzaria/a8f66f1a56b4a7c1ac0b0abf858d0eec0ae13385/keyboard-navigation/5-plugin-escape-before.png"> | Escape סוגר רק את התפריט<br><img width="480" src="https://raw.githubusercontent.com/mmichaelush/otzaria/a8f66f1a56b4a7c1ac0b0abf858d0eec0ae13385/keyboard-navigation/5-plugin-escape-after.png"> |
| היסטוריה: מקש התפריט לא עושה כלום בשורה המסומנת<br><img width="480" src="https://raw.githubusercontent.com/mmichaelush/otzaria/a8f66f1a56b4a7c1ac0b0abf858d0eec0ae13385/keyboard-navigation/6-history-menu-key-before.png"> | התפריט של השורה נפתח<br><img width="480" src="https://raw.githubusercontent.com/mmichaelush/otzaria/a8f66f1a56b4a7c1ac0b0abf858d0eec0ae13385/keyboard-navigation/6-history-menu-key-after.png"> |


## שינוי חזותי? (מערכת העיצוב)

לפני הפתיחה:

- [ ] אין PR פתוח אחר על אותו נושא, והענף מעודכן מול `dev`
- [ ] אין ב-PR קבצים שלא קשורים לשינוי
- [ ] ההכרעות העיצוביות שהשינוי נשען עליהן כבר אושרו (`DESIGN_DECISIONS.md`)
- [ ] `dart tool/ui_lint_cli.dart` נקי. גידול ב-`baseline.json` דורש תווית `ui-baseline`, ושינוי ב-PNG של golden דורש תווית `goldens-approved`

בתיאור:

1. **מטרה:** שאפשר יהיה לעבוד בכל התוכנה מהמקלדת, באותם כללים בכל מסך ובכל מערכת.
2. **הכרעות (DD-xx):** אין הכרעה חדשה. השינוי מיישם את DESIGN_SYSTEM §3.1 (חוזה המקלדת של דיאלוג, DD-08) ו־§6.2, ומפרט אותם. שינוי אחד בהבטחה למפתחי תוספים: Escape במסך מלא שייך קודם לדף, ולכן תוסף שחוסם כל Escape יכול להישאר במסך מלא. כפתור היציאה, "חזור" ו־F11 עדיין יוצאים. התיעוד עודכן.
3. **מה תוקן:** ראו "מה השינוי". הסיבות העיקריות: בדיקת הכרטיסייה כולה במקום הספר הפעיל בה; הסתרה שלא מוציאה ממעבר Tab; טיפול במקש בלי לבדוק מקשי צירוף; ומאזינים שרק צופים במקש ולא עוצרים אותו.
4. **קבצי תשתית שהשתנו:** `lib/shortcuts/`, ‏`lib/widgets/misc/` (ניווט דיאלוגים, תפריטים, תצוגת קישור, גלילה אוטומטית), ‏`lib/widgets/layout/` (שתי החלוניות), ‏`lib/widgets/navigation/`, ‏`lib/widgets/dialogs/`, ‏`lib/widgets/lists/`, ‏`lib/utils/ui/editable_focus.dart`, ‏`packages/otzaria_context_menu` (פונקציה אחת). חדשים ומשותפים: `SearchSelectionList`, ‏`MarkedListRow`, ‏`revealListItem`, ‏`PanelTabView`, ‏`page_keys.dart` (מקשי הדפדוף), ‏`HiddenContentTickerMode`. ב־`theme` וב־`tool/ui_lint` אין שינוי.
5. **רכיבים ומסכים מושפעים:** קורא הטקסט, צורת הדף, PDF, מפרשים, חיפוש רגיל וחכם, איתור, ספרייה, היסטוריה, סימניות, שולחנות, הערות, לוח שנה, שמור וזכור, תיקון קוראים, מדות, מילון ארמי, ביוגרפיות, הגדרות, תוספים, דיאלוגים ותפריטים.
6. **השפעה על התנהגות:** בעכבר ובמגע אין שינוי, חוץ מכפתורי פעולה שנראים עכשיו גם כשהם במיקוד. שינויים שכדאי לדעת: ב־Mac קיצורי שלושת הכלים עברו מ־Control ל־Cmd; ב־Linux וב־Windows Shift+Enter כבר לא מאשר דיאלוג; שאלת המחיקה אחרי חילוץ ספרייה נפתחת על "לא למחוק".
7. **צילומי לפני/אחרי:** בטבלה למעלה, באותו חלון 1366×850 ובאותו ספר.
8. **בדיקות שהורצו:** כל הבדיקות: 43,854 עברו. 20 נכשלו בסביבה המקומית, ואותן 20 נכשלות שם גם ב־`dev` בלי השינוי (הרשאות קבצים). `packages/otzaria_context_menu`: ‏224 עברו. `dart analyze`, ‏`dart format` ו־`ui_lint` נקיים בכל קומיט. כל תיקון התנהגות קיבל בדיקה שנכשלת על הקוד הקודם. הרצה חיה ב־Linux: כל 68 הקיצורים, בברירת המחדל ואחרי שינוי, והדפדוף במסכים הראשיים.
9. **בדיקות שלא הורצו:** Windows, ‏macOS, ‏Android ו־iPadOS בהרצה חיה ועם מקלדת פיזית; שם יש רק בדיקות רכיב שמדמות את המערכת. בהרצה החיה ב־Linux לא נבדקו תוצאות החיפוש החכם, ביוגרפיות ועמוד הגמרא הקבוע, כי הנתונים או השרת שלהם לא היו בסביבה. תמונות ה־golden מצוירות ב־CI.
10. **חריגים שנשארו:** אין הערות `ui-lint: allow` חדשות ואין שינוי ב־baseline.
11. **סיכוני רגרסיה:** סדר הפוקוס אחרי סגירת חלוניות, ו־Enter בדיאלוגים שבנו טיפול משלהם. שניהם מכוסים בבדיקות.
12. **PRs קשורים:** הענף בנוי על `dev` של 2.1.2027, אחרי #8679 (מסך הקיצורים החדש), #8621, ‏#8586 ו־#8576. נבדק מיזוג מקומי מול כל ה־PRs הפתוחים שנוגעים באותם קבצים. התנגשות טקסט קטנה יש עם:
    - #8693: `attached_libraries_panel.dart`, ‏`pdf_search_screen.dart`, ‏`search_scope_menu.dart`, ‏`app_popup_menu.dart`, שהוא מפצל.
    - #8713: `library_panel.dart`, ‏Backspace בשדה הריק.
    - #8641, ‏#8582 ו־#8583: קובץ אחד בכל אחד.
    - #8584, ‏#8737 ו־#8346: קובצי בדיקה בלבד.
    - #8046, ‏#8156 ו־#3036: כבר מתנגשים עם `dev` היום, וכאן נוספים כמה קבצים.
    מי שימוזג שני יפתור.

מדריך קצר למפתחים, עם הכללים ורשימת בדיקה למסך חדש: `docs/agent_keyboard_reference.md`.
