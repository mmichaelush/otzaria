# מה השינוי?

"צפיפות ממשק" במצב מצומצם הקטינה עד היום בעיקר סרגלים, לשוניות ותפריטים. ה-PR מרחיב אותה לתוכן המסכים עצמם, כדי שבמסך קטן ייכנס יותר: הספרייה, תוצאות החיפוש ועצי הניווט, חלוניות הצד של הקורא, תמונות העמודים ב-PDF, ההגדרות, הכלים, ההיסטוריה, הסימניות, מרחבי העבודה והדיאלוגים.

**ברגיל אין שינוי.** כל מידה חדשה מחזירה ברגיל בדיוק את הערך של היום, וצילומי "לפני" ו"אחרי" ברגיל זהים פיקסל לפיקסל (חוץ מסמן הטקסט המהבהב).
אין הגדרה חדשה, וספי "אוטומטי" לא השתנו. לא קטנים: גופן הספרים והמפרשים, ההגדלה ב-PDF, טבעות הפוקוס ושטחי הלחיצה במגע.

## קישור לבעיה

אין issue פתוח. ההמשך של #7857 (בורר גודל כרטיסים בספרייה, נסגר בלי מיזוג): רעיונות הפריסה ממנו נכנסו כחלק מהצפיפות, בלי בורר נפרד.

## הצהרות התורם

- [ ] אני מאשר שה-PR שלי עומד ב[תנאי התרומה המפורטים ב-README](https://github.com/Otzaria/otzaria/blob/dev/README.md#תנאי-תרומה-חובה-לקריאה)
- [ ] פיצ'ר חדש? — זו הרחבה של הגדרה קיימת ("צפיפות ממשק"), לא פיצ'ר חדש. ההחלטה בידי המתחזקים.
- [x] שינוי UI? — צירפתי צילומי מסך לפני/אחרי בסוף התיאור
- [x] הרצתי `flutter analyze` על הקוד ואין שגיאות (נקי בכל אחד מ-6 הקומיטים)

## צילומי מסך (חובה בשינוי UI)

גרסת Linux release אמיתית, חלון 1024×600 (מחשב נייד קטן), ספריית בדיקה זהה, "צפיפות ממשק" = מצומצם. לפני = `dev` (`f4a5074dc`), אחרי = הענף הזה. כל תמונה: לפני משמאל, אחרי מימין.

| מסך | לפני / אחרי |
|------|------|
| ספרייה, תוצאות איתור: 8 כרטיסי ספר במקום 6 | ![](https://raw.githubusercontent.com/mmichaelush/otzaria/21d3a8c0d4a9de9698ada8dcb59c1505892de76a/compact-density/compare/01b-library-grid-books.png) |
| ספרייה, תיקיות: כרטיסים נמוכים בשלוש עמודות | ![](https://raw.githubusercontent.com/mmichaelush/otzaria/21d3a8c0d4a9de9698ada8dcb59c1505892de76a/compact-density/compare/01-library-grid.png) |
| ספרייה ברשימה: 9 שורות במקום 7 | ![](https://raw.githubusercontent.com/mmichaelush/otzaria/21d3a8c0d4a9de9698ada8dcb59c1505892de76a/compact-density/compare/11b-library-list-books.png) |
| ספר עם תוכן עניינים | ![](https://raw.githubusercontent.com/mmichaelush/otzaria/21d3a8c0d4a9de9698ada8dcb59c1505892de76a/compact-density/compare/02-book-toc.png) |
| ספר עם תוכן עניינים ומפרשים | ![](https://raw.githubusercontent.com/mmichaelush/otzaria/21d3a8c0d4a9de9698ada8dcb59c1505892de76a/compact-density/compare/03-book-toc-commentary.png) |
| PDF, חלונית הניווט: 12 שורות במקום 9 | ![](https://raw.githubusercontent.com/mmichaelush/otzaria/21d3a8c0d4a9de9698ada8dcb59c1505892de76a/compact-density/compare/04-pdf-sidebar.png) |
| תוצאות חיפוש | ![](https://raw.githubusercontent.com/mmichaelush/otzaria/21d3a8c0d4a9de9698ada8dcb59c1505892de76a/compact-density/compare/10-search-results.png) |
| הגדרות › מראה | ![](https://raw.githubusercontent.com/mmichaelush/otzaria/21d3a8c0d4a9de9698ada8dcb59c1505892de76a/compact-density/compare/05-settings-design.png) |
| כלים: 5 בשורה במקום 4 | ![](https://raw.githubusercontent.com/mmichaelush/otzaria/21d3a8c0d4a9de9698ada8dcb59c1505892de76a/compact-density/compare/06-tools.png) |
| היסטוריה | ![](https://raw.githubusercontent.com/mmichaelush/otzaria/21d3a8c0d4a9de9698ada8dcb59c1505892de76a/compact-density/compare/07-history-dialog.png) |
| סימניות | ![](https://raw.githubusercontent.com/mmichaelush/otzaria/21d3a8c0d4a9de9698ada8dcb59c1505892de76a/compact-density/compare/08-bookmarks-dialog.png) |
| איתור מקורות | ![](https://raw.githubusercontent.com/mmichaelush/otzaria/21d3a8c0d4a9de9698ada8dcb59c1505892de76a/compact-density/compare/09-find-ref-dialog.png) |

ברגיל, לדוגמה (זהה):

| מסך | לפני / אחרי |
|------|------|
| ספרייה, תוצאות איתור | ![](https://raw.githubusercontent.com/mmichaelush/otzaria/21d3a8c0d4a9de9698ada8dcb59c1505892de76a/compact-density/regular-compare/01b-library-grid-books.png) |
| PDF | ![](https://raw.githubusercontent.com/mmichaelush/otzaria/21d3a8c0d4a9de9698ada8dcb59c1505892de76a/compact-density/regular-compare/04-pdf-sidebar.png) |
| תוצאות חיפוש | ![](https://raw.githubusercontent.com/mmichaelush/otzaria/21d3a8c0d4a9de9698ada8dcb59c1505892de76a/compact-density/regular-compare/10-search-results.png) |

## שינוי חזותי? (מערכת העיצוב)

לפני הפתיחה:

- [x] אין PR פתוח אחר על אותו נושא, והענף מעודכן מול `dev`
- [x] אין ב-PR קבצים שלא קשורים לשינוי
- [ ] ההכרעות העיצוביות שהשינוי נשען עליהן כבר אושרו (`DESIGN_DECISIONS.md`) — הרחבה של DD-10; הערכים לאישור בעל הפרויקט (פירוט למטה)
- [x] `dart tool/ui_lint_cli.dart` נקי. ה-baseline רק קטן (560 → 552); אין שינוי ב-PNG של golden

1. **מטרה:** במסך קטן לראות יותר תוכן בלי לשנות את המראה הרגיל.
2. **הכרעות (DD-xx):** DD-10 (צפיפות, `AppDensity` כמקור יחיד), DD-15 (ספי "אוטומטי" לא השתנו), DD-16 (מסך מלא בדיאלוג לפי גודל החלון, לא לפי הצפיפות), §2.5.6 (שטחי לחיצה).
3. **מה תוקן:** במצומצם רוב שטח המסכים נשאר בריפוד ובגדלים קבועים, ולא הגיב להגדרה.
4. **קבצי תשתית שהשתנו:** `lib/theme/app_density.dart` (מידות לפי תפקיד: `cardPadding` 12→8, `listItemGap` 8→4, `sectionGap` 24→16, `titleContentGap` 12→8, `panelPadding` 16→8, `listRowPadding` 16/12→12/8, `treeRowVerticalPadding` 8→4, `panelTabHeight` 44→36, `dialogPadding` 24/16→16/8), `lib/theme/app_tokens.dart` (`panelTabHeightCompact`), `lib/widgets/` (`NavTreeTile`, `ResultCardFrame`, `ItemsListView`, `ListIconBadge`, `AppDialogFrame`, `AppDialogHeader`, `NavSidePanel`, `PanelTabHeader`), `tool/ui_lint/baseline.json`, `docs/design-system`.
5. **רכיבים ומסכים מושפעים (במצומצם בלבד):**
   - ספרייה: רוחב יעד לעמודה 200 במקום 250 ועד 6 עמודות, גובה כרטיס לפי התוכן, ריווח 8 במקום 14, תג 24 במקום 32, ריפוד 8/4 במקום 14/10, כרטיסי תיקייה נמוכים בכל רוחב, הזחה ברשימה 12 במקום 18.
   - עצי ניווט (`NavTreeTile`): ריפוד 4 במקום 8, תג 22 במקום 26; במגע השורה לא יורדת מ-40.
   - כרטיסי תוצאות (חיפוש, חכם, מקורות חיצוניים, הערות): ריפוד 8, רווח 4 בין כרטיסים.
   - חלוניות צד: לשונית 36; PDF: פריט תמונת עמוד 180 במקום 266 (גם בחישוב הגלילה לעמוד הנוכחי).
   - הגדרות: שורות נמוכות (40 בדסקטופ, 48 במגע), ריווח בין כרטיסים 16.
   - כלים: קוביות של 72, עד 6 בשורה; היסטוריה, סימניות ומרחבי עבודה צפופים יותר; דיאלוגים: ריפוד 16/8 ורצועת כותרת נמוכה.
6. **השפעה על התנהגות:** אין. ניווט מקלדת בספרייה ובכלים מחשב עמודות וגבהים לפי הפריסה החדשה; הגלילה לעמוד הנוכחי ב-PDF מתעדכנת כשהצפיפות מתחלפת.
7. **צילומי לפני/אחרי:** למעלה.
8. **בדיקות שהורצו:** `flutter analyze` (כל המאגר, ובכל קומיט), `ui_lint_cli --check`, `ui_lint_test`, `ci_enforcement_catalog_test`, ובדיקות חדשות לכל רכיב: במצומצם קטן יותר וברגיל הערך הקודם בדיוק. הורצו: test/library, test/search, test/find_ref, test/semantic_search, test/theme, test/design_system, test/settings, test/history, test/bookmarks, test/widgets, test/text_book, test/pdf_book, test/tools, test/workspaces. סך הכול כ-19,000 בדיקות עברו. 3 נכשלות גם ב-`dev` באותה סביבה (הרשאות קבצים כשרצים כ-root: `orphan_library_service_test`, `personal_books_import_service_test`, `semantic_models_test`).
9. **בדיקות שלא הורצו:** goldens (רצים רק ב-Windows; ברגיל לא אמור להיות שינוי), Android/iOS על מכשיר.
10. **חריגים שנשארו:** אין הערות `ui-lint: allow` חדשות. 8 רשומות baseline נמחקו כי החריגות תוקנו.
11. **סיכוני רגרסיה:** כרטיס ספר צפוף עם שם ארוך מאוד או בהגדלת טקסט גבוהה (הבדיקות האוטומטיות מכסות הגדלת טקסט; בהרצה החיה נבדק רק טקסט רגיל); תוספים שמציירים בתוך חלוניות לא מושפעים.
12. **PRs קשורים:** #7857 (נסגר).

🤖 Generated with [Claude Code](https://claude.com/claude-code)
