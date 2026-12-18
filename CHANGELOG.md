## 1.5.0 - 2026.12.18

- Replace the two separate reject buttons in the moderator Suggestions and Missing Words queues with a single **`Татгалзах ▾`** dropdown menu containing the two built-in reasons (`Кирилл бичгийн алдаатай`, `Кирилл үг биш`) and a custom reason option (`Бусад шалтгаан...`).
- Add a custom rejection reason dialog with non-empty trimmed validation and keyboard ergonomics (`R` shortcut to open, auto-focused text field, `Enter` to submit, `Esc` to cancel, focus restoration on close, and direct `2`/`3` shortcuts preserved).

## 1.4.0 - 2026.12.18

- Add Mongolian nirugu (`U+180A`, `᠊`) support using `_` as the Latin shortcut (also mapping deprecated `ZWJ` / `U+200D` to `_`), and add a `Nirugu (_)` key to the virtual keyboard in `AddEditWordDialog` and `EditSuggestionDialog`.
- Display the app version (`v1.4.0`) in `DesktopStatusBar` (desktop/tablet) and in the footer of `PrivacySettingsDialog` (desktop and mobile).

## 1.3.2 - 2026.11.20

- Enable `--web-content-hash` builds with inlined `flutter_bootstrap.js`, automatic legacy service worker unregistration, and stale bundle pruning during deploy to prevent browser/Cloudflare cache staleness after updates.
- Auto-clean already-known words (including whitespace-padded and Cyrillic case-variant entries) from `unknown_logs` at startup and across word additions, replacements, and suggestion approvals while keeping abbreviations separate from regular lowercase words.

## 1.3.1 - 2026.11.20

- Fix Moderator View double-submit/navigation queue races, stale word-check overwrites, silent delete/primary failures, and missing-word pagination/count caps.
- Add explicit action selector (`replace`, `add_secondary`, `add_primary`) in `EditSuggestionDialog`, fix explanation clearing, and omit auto-generated ECK import notes unless customized.
- Protect comment-bearing error reports from auto-resolution and submit unchanged-spelling reports cleanly as text-only reports.
- Preserve newlines/paragraph breaks during conversion and fix compound punctuation (`...`, `?!`, `!?`) and per-paragraph paired straight quotes (`"` → `«...»`).
- Fix `LocalDictionaryService` persistence lock recovery after write errors, ALL-CAPS fallback lookup, and live token reconciliation after local edits.
- Fix non-moderator role visibility, empty-email header crash, unmapped Mongolian Unicode paste handling, dialog viewport clamping/wrapping, and controller/lifecycle leaks.
- Enforce the 512KB payload limit on chunked backend requests, harden `/admin/words` and CLI seed/setup scripts, and align Cyrillic validator rules with tokenizer.

## 1.3.0 - 2026.11.10

- Separate dictionary explanation from contributor comments and error reports.
- Support text-only error reporting and deletion requests without mandatory request-type categorization.
- 30-day local dictionary override retention on known words until exact `(cyrillic, menksoft)` pair matches server.
- Dedicated ambiguity options: "Өөр хувилбар нэмэх" (add variant) and "Алдаа мэдээлэх / Засах" (report/edit).
- Moderator workstation with existing definition cards, replacement, secondary variant, and resolve-only actions.
- Direct definition controls: set primary, edit in place, or delete definition.
- Fixed primary badge in dictionary browse view and accurate total queue count tracking.

## 1.2.0 - 2026.11.06

- Implement local-first word persistence using `LocalDictionaryService` backed by `SharedPreferences`.
- Display locally resolved words in converter with green dotted underline styling.
- Add "Миний үгс" (My Words) tab in dictionary browse view with search and delete capabilities.
- Support word deletion in `AddEditWordDialog`.
- Background silent purge of local words once recognized by central dictionary.

## 1.1.3 - 2026.11.03

- Update web favicon and PWA app icons with branded Mongolian calligraphy logo.

## 1.1.2 - 2026.11.02

- Fix font asset permissions (chmod 644) preventing HTTP 403 Forbidden on production web server.
- Ensure world-readable permissions (a+rX) on deployed web root in deployment workflow.
- Declare CSS @font-face in index.html for reliable browser font loading.

## 1.1.1 - 2026.11.02

- Update mongol package to 11.2.0. Supports emoji, CJK, and trailing space alignment.
- Migrate Material design imports across frontend to package:material_ui.

## 1.1.0 - 2026.11.02

- Mobile-responsive web interface with two-tab segmented toggle and `IndexedStack` state preservation.
- Touch-friendly homonym ambiguity bottom sheet with Menksoft script and Latin transliteration.
- Menksoft font preloading and zero-dependency inline HTML/CSS splash spinner.
- SQLite concurrency hardening (`PRAGMA busy_timeout = 5000`) and decoupled async unknown word logging.
- Cloudflare `CF-Connecting-IP` session composite keying and 512KB payload ceiling.
- Automated tests across backend and mobile frontend components.

## 1.0.0 - 2026.09.17

- Flutter frontend.
- Dart/Pocketbase backend.
- Desktop UI style.
- Moderator tools.
- Support dual meanings.

## Pre-1.0 

- https://github.com/suragch/mongol_converter