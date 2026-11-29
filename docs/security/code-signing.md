# חתימת קוד והפצה מאובטחת — ארכיטקטורה

## שלוש שכבות משלימות

| שכבה | מטרה | מנגנון |
|---|---|---|
| חתימה טבעית של מערכת ההפעלה | EXE, DLL, APP, APK, RPM | Authenticode, `codesign`, `rpmsign`, חתימת APK |
| חתימת הפצה עצמאית של `otzaria.org` | כל קובץ הפצה (ZIP, JSON, DB, ארכיונים) | OpenPGP על `SHA256SUMS` ועל מניפסט ההפצה |
| GitHub Artifact Attestations | מקור הבנייה והתוצר הסופי | `actions/attest`, זהות OIDC זמנית |

חתימת ההפצה העצמאית נשארת לצמיתות, גם אחרי קבלת תעודה מסחרית: היא אינה תלויה בספק.

> **תעודה עצמאית אינה מוכרת** ל-Windows ול-Apple. היא מזהה את המפרסם ומאפשרת אימות
> מול טביעת אצבע ידועה; היא לא נותנת אמון אוטומטי ולא מסירה אזהרות SmartScreen/Gatekeeper.
> אין להציג אותה כמוכרת.

## זהות

`CN=otzaria.org`, `O=Otzaria Project`, `C=IL`, גיבוב SHA-256, EKU חתימת קוד.
המקור היחיד לערכים: [`tool/signing/policy.json`](../../tool/signing/policy.json).

## מפתחות נפרדים לכל פלטפורמה

Windows, macOS, חתימת ההפצה (OpenPGP), RPM ו-Android הם מפתחות שונים. אין מפתח אחד
לכולם. Attestations משתמשים בזהות OIDC זמנית ולכן אין להם מפתח קבוע.
פירוט ושמות הסודות: [`key-management.md`](key-management.md).

## ממשק ספקים

כל מנגנון חתימה הוא `SigningProvider` ([`tool/signing/common/provider.py`](../../tool/signing/common/provider.py)):
`initialize`, `validate_configuration`, `sign`, `verify`, `get_signer_identity`, `cleanup`.
הצינור בוחר ספק לפי `policy.json`:

```json
"signing": {
  "windows": { "provider": "self_signed", "identity": "otzaria.org" },
  "macos":   { "provider": "self_signed", "identity": "otzaria.org" },
  "linux":   { "provider": "openpgp" },
  "android": { "provider": "existing_keystore" },
  "release_manifest": { "provider": "openpgp" }
}
```

כללים מחייבים:

- **אין נסיגה שקטה** לחתימה חלשה יותר: `allowFallbackToWeakerProvider` חייב להיות `false`
  (נאכף בבדיקות) וספק לא מוכר הוא שגיאה.
- `cleanup` נקרא תמיד, גם בכישלון, ומוחק מאגרי מפתחות זמניים.
- `verify` דורש שהחותם מורשה לפי טביעת אצבע, לא רק שהחתימה תקינה.

מה קיים כיום: הממשק, מאמת ה-policy, ספק `existing_keystore` (Android, אימות בלבד).
ספקי Windows/macOS/OpenPGP ייכנסו ב-PR 2 ו-PR 3. תוספת ספק מסחרי: ראו
[`certificate-migration.md`](certificate-migration.md).

## Windows: מדיניות רכיבים (`components.json`)

כל קובץ PE בעץ ההפצה (`build\windows\<arch>\runner\Release`, וכל מה שהמתקינים מתקינים ממנו) שייך לאחת
מארבע מחלקות ב-[`tool/signing/windows/components.json`](../../tool/signing/windows/components.json), והמאמת
([`verify_signatures.ps1`](../../tool/signing/windows/verify_signatures.ps1)) אוכף את הכלל של **המחלקה שלו**:

| מחלקה | כלל | דוגמאות (מהעץ האמיתי של 0.9.98.3, 39 קובצי PE בכל ארכיטקטורה) |
|---|---|---|
| `otzariaOwned` | חייב לשאת **חתימת אוצריא** (טביעת אצבע מורשית), תקינה, עם חותמת זמן. חתימת ספק תקינה **אינה** מתקבלת, וגם לא "בלי חתימה" | `otzaria.exe`, `otzaria_launcher.exe`, `otzaria_updater.exe`, `crashpad_handler.exe`, כל `*_plugin.dll`, `search_engine.dll`, `sentry.dll`, `unins000.exe` (בהתקנה), וגם `pdfium.dll` ו-`sqlite3.dll` (בינאריים של צד שלישי שמגיעים בלי חתימה; חותמים עליהם כדי ששינוי בהם יתגלה) |
| `thirdParty.vendorSigned` | חתימה תקינה של ספק ברשימה (`Microsoft Windows`, `Microsoft Windows Software Compatibility Publisher`, `Microsoft Corporation`) ולא חתימת אוצריא | `msvcp140*.dll`, `vcruntime140*.dll`, `concrt140.dll`, `vccorlib140.dll`, `WebView2Loader.dll`, `onnxruntime\onnxruntime.dll` |
| `thirdParty.pinnedUnsigned` | בלי חתימה, זהה בייט-לבייט ל-SHA-256 מקובע | `zstd.exe` (1.5.7) |
| `engine` | `flutter_windows.dll` (המנוע המותאם): ה-SHA-256 שווה ל-`PATCHED_FLUTTER_DLL_SHA256` שהבנייה קיבעה (`-EngineSha256`); אינו נחתם | `flutter_windows.dll` |

המאמת נכשל גם על: קובץ PE שאינו ברשימה כלל (**זיהוי לפי כותרת MZ/PE, לא לפי סיומת** — גם `payload.bin`),
קובץ עם סיומת של קובץ הרצה (`.exe .dll .sys .ocx .pyd .node .scr .cpl .drv ...`) שאינו PE תקין (נכשל בהודעה
ברורה, לא מדולג), רכיב חובה חסר, ו-`flutter_windows.dll` שאין לו חותם מקובע. ה-`sign_tree.ps1` מסווג את כל העץ
**לפני** שהוא חותם משהו, ולא חותם קובץ שלא הוצהר עליו (המפתח לא חותם על קובץ שאיש לא ציין). קובץ PE חדש
(תוסף חדש, ספרייה חדשה) מחייב עדכון `components.json` באותו PR; זה כישלון מכוון.

### למה `zstd.exe` ו-`7za.exe` אינם נחתמים בחתימת אוצריא
מדיניות לבינאריים של צד שלישי שנארזים: **קיבוע בגיבוב ללא חתימה מחדש**. הסיבות: (1) חתימה מוסיפה חותמת זמן
שמשתנה בכל שחרור, ולכן `zstd.exe` היה נשלח מחדש בכל עדכון דיפרנציאלי (הקובץ היום זהה בייט-לבייט בין שחרורים);
(2) חתימת אוצריא על בינארי של אחר מרמזת על אחריות שאין לנו עליו; (3) ההגנה אינה נחלשת: קובץ שונה בכל בית נכשל
באימות. המקור **מקובע בגרסה מדויקת וב-SHA-256 של הארכיון ושל הקובץ המחולץ**
(`stage_third_party.ps1`, `installerPayload` ב-`components.json`; zstd v1.5.7, 7-Zip 26.05), אותו מקור ל-x64, ל-ARM64
(zstd של x64 באמולציה) ולמתקיני ה-FULL. אין עוד `releases/latest`. הקבצים בתוך המתקינים מכוסים בחתימת המתקין.

### סדר הפעולות (x64 ו-ARM64)
`בנייה → מעדכן דיפרנציאלי → חותם שחרור (Stamp) → zstd מקובע → חתימה (sign_tree) → אימות מול components.json → ZIP →
מתקינים → מניפסט קובצי ההתקנה`. כל שינוי בעץ קודם לחתימה האחרונה, והאימות רץ על העץ שנארז. ה-job של המתקין הרגיל
מאמת שוב את העץ שהוא מפרס מה-ZIP. הוכחה בהרצה אמיתית: `signing_install_windows.yml` (חותם את העץ האמיתי של
0.9.98.3 במפתח בדיקה, בונה את `otzaria.iss`/`otzaria_full.iss`/`download_assistant.iss` האמיתיים, מתקין בשקט (רגיל,
FULL ונייד), מאמת את כל קובצי ה-PE שעל הדיסק מול המדיניות ומול העץ החתום, מריץ את ה-uninstaller החתום ומוכיח שהתיקייה
נמחקה). מה שלא רץ שם: ספרייה אמיתית (רק תוכן-ממלא קטן, הסקריפט עצמו אמיתי), אשף עם ממשק, והרצת האפליקציה אחרי ההתקנה.

## סביבות הרצה

| הרצה | חתימה |
|---|---|
| PR רגיל / ממזלג | `signing_guard.yml` סורק את הקבצים וההיסטוריה לאיתור סודות. בדיקות כלי החתימה רצות בשינויים רלוונטיים עם `run-ci`. |
| CI רגיל | בלי חתימה או מפתח בדיקות |
| Release רשמי | חתימת production, בסביבת GitHub Environment `production-signing` עם מאשרים |

## כלים ומבנה

```
tool/signing/
  policy.json          # מקור האמת לתצורה (JSON ולא YAML: stdlib בלבד, בלי תלות ב-PyYAML)
  common/              # provider, policy, secret_guard, key_expiry
  providers/           # existing_keystore (נוכחי); self_signed/openpgp (PR 2-3)
  keys/                # מפתחות ציבוריים ו-keyring.json בלבד
  scripts/             # יצירת מפתחות חד-פעמית: new_openpgp_keys.sh, new_windows_certificate.ps1, new_macos_identity.sh
  tests/               # unittest
```

הרצת הבדיקות מהשורש: `python3 -m unittest discover -s tool/signing/tests -t tool -v`.
