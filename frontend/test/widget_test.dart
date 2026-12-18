import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app_version.dart';
import 'package:frontend/main.dart';
import 'package:frontend/services/latin_ime.dart';
import 'package:frontend/token.dart';
import 'package:frontend/ui/desktop/components/desktop_button.dart';
import 'package:frontend/ui/desktop/components/desktop_header.dart';
import 'package:frontend/ui/desktop/components/desktop_status_bar.dart';
import 'package:frontend/ui/dialogs/add_edit_word_dialog.dart';
import 'package:frontend/ui/dialogs/privacy_settings_dialog.dart';
import 'package:frontend/ui/dictionary/dictionary_browse_view.dart';
import 'package:frontend/ui/moderator/edit_suggestion_dialog.dart';
import 'package:frontend/ui/moderator/moderator_page.dart';
import 'package:mongol/mongol.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('LatinIme Unit Tests', () {
    test('Transliterates Latin characters into Menksoft codes', () {
      final menksoft = LatinIme.latinToMenksoft('monggol');
      expect(menksoft.isNotEmpty, true);

      // Verify that Menksoft to Unicode works
      final unicode = LatinIme.menksoftToUnicode(menksoft);
      expect(unicode.isNotEmpty, true);
    });

    test('Handles MVS and FVS4 correctly', () {
      final withMvs = LatinIme.latinToMenksoft('nom-a');
      expect(withMvs.isNotEmpty, true);

      final withFvs4 = LatinIme.convertLatinToMongolianUnicode('h4');
      expect(withFvs4.codeUnitAt(1), 0x180F); // Mongol.fvs4
    });

    test('Handles nirugu (_) and ZWJ mapping and round-trips correctly', () {
      expect(LatinIme.convertLatinToMongolianUnicode('a_'), 'ᠠ\u180A');
      expect(LatinIme.convertLatinToMongolianUnicode('ni_'), 'ᠨᠢ\u180A');
      expect(LatinIme.convertLatinToMongolianUnicode('v_'), 'ᠤ\u180A');
      expect(LatinIme.convertLatinToMongolianUnicode('_'), '\u180A');

      expect(LatinIme.convertToLatin('ᠠ\u180A'), 'a_');
      expect(LatinIme.convertToLatin('ᠨᠢ\u180A'), 'ni_');
      expect(LatinIme.convertToLatin('ᠤ\u180A'), 'v_');
      expect(LatinIme.convertToLatin('ᠠ\u200D'), 'a_');

      for (final latin in ['a_', 'ni_', 'v_', '_', '_a', '_a_']) {
        final menksoft = LatinIme.latinToMenksoft(latin);
        expect(LatinIme.menksoftToLatin(menksoft), latin);
      }

      expect(
        LatinIme.menksoftToUnicode(LatinIme.latinToMenksoft('a_')),
        'ᠠ\u180A',
      );
      expect(
        LatinIme.menksoftToUnicode(LatinIme.latinToMenksoft('ni_')),
        'ᠨᠢ\u180A',
      );
      expect(
        LatinIme.menksoftToUnicode(LatinIme.latinToMenksoft('v_')),
        'ᠤ\u180A',
      );
    });

    test('Converts Menksoft back to Latin transliteration', () {
      const latin = 'monggol';
      final menksoft = LatinIme.latinToMenksoft(latin);
      final derivedLatin = LatinIme.menksoftToLatin(menksoft);
      expect(derivedLatin, latin);
    });

    test(
      'Detects Mongolian script and converts to Latin with whitespace trimming',
      () {
        // Cyrillic and English should not be detected as Mongolian script
        expect(LatinIme.containsMongolianScript('hello world'), false);
        expect(LatinIme.containsMongolianScript('Сайн байна уу'), false);
        expect(LatinIme.containsMongolianScript('12345'), false);

        // Mongolian Unicode
        const unicodeMongol = 'ᠮᠣᠩᠭᠣᠯ';
        expect(LatinIme.containsMongolianScript(unicodeMongol), true);
        final latinFromUnicode = LatinIme.convertToLatin(
          '   $unicodeMongol   ',
        );
        expect(latinFromUnicode, 'mqNgql');

        // Menksoft PUA
        final menksoft = LatinIme.latinToMenksoft('nom');
        expect(LatinIme.containsMongolianScript(menksoft), true);
        final latinFromMenksoft = LatinIme.convertToLatin('  $menksoft  ');
        expect(latinFromMenksoft, 'nom');

        // NNBS (U+202F) mapped to hyphen (-)
        const withNnbs = 'ᠮᠣᠩᠭᠣᠯ\u202Fᠤᠨ';
        expect(LatinIme.convertToLatin(withNnbs), 'mqNgql-vn');
      },
    );

    test('Identifies abbreviations and normalizes Cyrillic words', () {
      expect(LatinIme.isAbbreviation('МУИС'), true);
      expect(LatinIme.isAbbreviation('УИХ-ын'), true);
      expect(LatinIme.isAbbreviation('Монгол'), false);
      expect(LatinIme.isAbbreviation('ном'), false);

      expect(LatinIme.normalizeCyrillic('МУИС'), 'МУИС');
      expect(LatinIme.normalizeCyrillic('УИХ-ын'), 'УИХ-ын');
      expect(LatinIme.normalizeCyrillic('Монгол'), 'монгол');
      expect(LatinIme.normalizeCyrillic('Ном'), 'ном');
    });

    test(
      'convertPunctuationToMenksoft handles compound punctuation and paired straight quotes',
      () {
        expect(LatinIme.convertPunctuationToMenksoft('...)'), '\uE235\uE254');
        expect(LatinIme.convertPunctuationToMenksoft('?!"'), '\uE24E\uE259');
        expect(
          LatinIme.convertPunctuationToMenksoft('"Сайн"\n"Баярлалаа"'),
          '\uE259Сайн\uE25A\n\uE259Баярлалаа\uE25A',
        );
      },
    );
  });

  group('App Version Tests', () {
    test('appVersion matches pubspec.yaml version', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final match = RegExp(
        r'^version:\s*([^+\s#]+)',
        multiLine: true,
      ).firstMatch(pubspec);
      expect(match, isNotNull);
      expect(appVersion, match!.group(1));
    });
  });

  group('Homonym Selection Reconciliation Tests', () {
    test('Reconciles homonym selections when text is unchanged', () {
      final oldTokens = [
        Token(
          type: 'word',
          original: 'гол',
          options: [
            TokenOption(menksoft: 'gvl_river'),
            TokenOption(menksoft: 'gol_reject'),
          ],
        ),
      ];
      final newTokens = [
        Token(
          type: 'word',
          original: 'гол',
          options: [
            TokenOption(menksoft: 'gvl_river'),
            TokenOption(menksoft: 'gol_reject'),
          ],
        ),
      ];
      final oldSelections = {0: 1}; // Selected option 1 (gol_reject)

      final reconciled = ConverterScreen.reconcileHomonymSelections(
        oldTokens: oldTokens,
        newTokens: newTokens,
        oldSelections: oldSelections,
      );

      expect(reconciled, {0: 1});
    });

    test(
      'Preserves homonym selections when a word is inserted earlier in the text',
      () {
        final oldTokens = [
          Token(
            type: 'word',
            original: 'гол',
            options: [
              TokenOption(menksoft: 'gvl_river'),
              TokenOption(menksoft: 'gol_reject'),
            ],
          ),
        ];
        // User inserted "Энэ " at the start
        final newTokens = [
          Token(
            type: 'word',
            original: 'энэ',
            options: [TokenOption(menksoft: 'ene')],
          ),
          Token(type: 'space', original: ' '),
          Token(
            type: 'word',
            original: 'гол',
            options: [
              TokenOption(menksoft: 'gvl_river'),
              TokenOption(menksoft: 'gol_reject'),
            ],
          ),
        ];
        final oldSelections = {0: 1};

        final reconciled = ConverterScreen.reconcileHomonymSelections(
          oldTokens: oldTokens,
          newTokens: newTokens,
          oldSelections: oldSelections,
        );

        // Token index shifted from 0 to 2, but selection is still option 1
        expect(reconciled, {2: 1});
      },
    );

    test(
      'Preserves homonym selections by menksoft value when option order changes',
      () {
        final oldTokens = [
          Token(
            type: 'word',
            original: 'гол',
            options: [
              TokenOption(menksoft: 'gvl_river'),
              TokenOption(menksoft: 'gol_reject'),
            ],
          ),
        ];
        // Dictionary returned options in different order
        final newTokens = [
          Token(
            type: 'word',
            original: 'гол',
            options: [
              TokenOption(menksoft: 'gol_reject'),
              TokenOption(menksoft: 'gvl_river'),
            ],
          ),
        ];
        final oldSelections = {0: 1}; // User picked 'gol_reject'

        final reconciled = ConverterScreen.reconcileHomonymSelections(
          oldTokens: oldTokens,
          newTokens: newTokens,
          oldSelections: oldSelections,
        );

        // In newTokens, 'gol_reject' is now at index 0
        expect(reconciled, {0: 0});
      },
    );

    test('Disambiguates multiple occurrences of the same word independently', () {
      final oldTokens = [
        Token(
          type: 'word',
          original: 'гол',
          options: [
            TokenOption(menksoft: 'gvl_river'),
            TokenOption(menksoft: 'gol_reject'),
          ],
        ),
        Token(type: 'space', original: ' '),
        Token(
          type: 'word',
          original: 'ба',
          options: [TokenOption(menksoft: 'ba')],
        ),
        Token(type: 'space', original: ' '),
        Token(
          type: 'word',
          original: 'гол',
          options: [
            TokenOption(menksoft: 'gvl_river'),
            TokenOption(menksoft: 'gol_reject'),
          ],
        ),
      ];
      // User selected option 0 for 1st 'гол' and option 1 for 2nd 'гол'
      final oldSelections = {0: 0, 4: 1};

      // Add a word at the beginning
      final newTokens = [
        Token(
          type: 'word',
          original: 'том',
          options: [TokenOption(menksoft: 'tom')],
        ),
        Token(type: 'space', original: ' '),
        ...oldTokens,
      ];

      final reconciled = ConverterScreen.reconcileHomonymSelections(
        oldTokens: oldTokens,
        newTokens: newTokens,
        oldSelections: oldSelections,
      );

      // 1st 'гол' is now at index 2 (option 0), 2nd 'гол' is at index 6 (option 1)
      expect(reconciled, {2: 0, 6: 1});
    });
  });

  group('Widget Tests', () {
    testWidgets('ConverterScreen loads with input field and convert button', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();

      // Check title
      expect(find.text('Кирилл ➜ ᠮᠣᠩᠭᠣᠯ'), findsOneWidget);

      // Check input field
      expect(find.byType(TextField), findsOneWidget);

      // Check convert button
      expect(find.text('Хөрвүүлэх'), findsOneWidget);

      // Check vertical Mongol text placeholder in empty output area
      expect(find.byType(MongolText), findsOneWidget);

      // Check subtle version number in desktop status bar
      expect(find.text('v$appVersion'), findsOneWidget);
    });

    testWidgets('Guest user sees Login button without persistent token', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();

      expect(find.text('Нэвтрэх'), findsOneWidget);
      expect(find.text('Шүүгч'), findsNothing);
      expect(find.text('Модератор'), findsNothing);
    });

    testWidgets('Font zoom controls adjust font size', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();

      // Initial font size 26pt
      expect(find.text('26pt'), findsOneWidget);

      // Tap A+
      await tester.tap(find.text('A+'));
      await tester.pumpAndSettle();

      expect(find.text('28pt'), findsOneWidget);

      // Tap A- twice
      await tester.tap(find.text('A-'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('A-'));
      await tester.pumpAndSettle();

      expect(find.text('24pt'), findsOneWidget);
    });

    testWidgets('Navigating to Dictionary tab opens dictionary search view', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();

      // Tap dictionary tab
      await tester.tap(find.text('Толь бичиг'));
      await tester.pumpAndSettle();

      expect(find.text('Толь бичиг хайх & шалгах'), findsOneWidget);
      expect(find.text('Хайх'), findsOneWidget);
    });

    testWidgets('Clicking Login button opens desktop login dialog', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Нэвтрэх'));
      await tester.pumpAndSettle();

      expect(find.text('Системд нэвтрэх'), findsOneWidget);
      expect(find.text('Имэйл / Нэвтрэх нэр'), findsOneWidget);
      expect(find.text('Нууц үг'), findsOneWidget);

      // Cancel
      await tester.tap(find.text('Цуцлах'));
      await tester.pumpAndSettle();

      expect(find.text('Системд нэвтрэх'), findsNothing);
    });

    testWidgets(
      'Main header does not render download button; Dictionary tab renders download button',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1280, 800);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(const MyApp());
        await tester.pumpAndSettle();

        // Main header does not render download icon
        expect(find.byIcon(Icons.download_outlined), findsNothing);

        // Tap dictionary tab
        await tester.tap(find.text('Толь бичиг'));
        await tester.pumpAndSettle();

        // Download button is available in the dictionary view
        expect(find.text('Толь татах (CSV)'), findsOneWidget);
      },
    );

    testWidgets(
      'AddEditWordDialog hides keyboard by default and toggles on button press',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (ctx) => AddEditWordDialog(
                        title: 'Үл мэдэгдэх үг: "тест"',
                        initialCyrillic: 'тест',
                        onSubmit:
                            ({
                              required cyrillic,
                              required menksoft,
                              context,
                              explanation,
                              comment,
                              isPrimary = true,
                            }) async {},
                      ),
                    );
                  },
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        );

        // Open the dialog
        await tester.tap(find.text('Open Dialog'));
        await tester.pumpAndSettle();

        // Keyboard should be hidden by default
        expect(find.byTooltip('Товчлуур харах'), findsOneWidget);
        expect(find.text('Эгшиг (Vowels)'), findsNothing);

        // Verify the keyboard icon is below the text fields on the right side
        final previewFinder = find.byType(MongolText);
        final keyboardButtonFinder = find.byTooltip('Товчлуур харах');
        final explanationFieldFinder = find.widgetWithText(
          TextField,
          'Тайлбар (заавал биш)',
        );
        expect(
          tester.getTopLeft(keyboardButtonFinder).dy,
          greaterThan(tester.getBottomLeft(explanationFieldFinder).dy),
        );
        expect(
          tester.getTopLeft(keyboardButtonFinder).dx,
          greaterThan(tester.getTopLeft(previewFinder).dx),
        );

        // Tap show keyboard button
        await tester.tap(keyboardButtonFinder);
        await tester.pumpAndSettle();

        // Keyboard should now be visible on the right side of the Mongolian preview
        expect(find.byTooltip('Товчлуур нуух'), findsOneWidget);
        expect(find.text('Эгшиг (Vowels)'), findsOneWidget);
        expect(find.text('_ Nirugu (_)', findRichText: true), findsOneWidget);

        final keyboardFinder = find.text('Эгшиг (Vowels)');
        expect(
          tester.getTopLeft(keyboardFinder).dx,
          greaterThan(tester.getTopLeft(previewFinder).dx),
        );

        // Tap hide keyboard button
        await tester.tap(find.byTooltip('Товчлуур нуух'));
        await tester.pumpAndSettle();

        // Keyboard should be hidden again
        expect(find.byTooltip('Товчлуур харах'), findsOneWidget);
        expect(find.text('Эгшиг (Vowels)'), findsNothing);
      },
    );

    testWidgets('Pressing Enter in AddEditWordDialog triggers onSubmit', (
      tester,
    ) async {
      bool submitted = false;
      String? submittedCyrillic;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (ctx) => AddEditWordDialog(
                      title: 'Үг нэмэх',
                      submitButtonText: 'Хадгалах',
                      initialCyrillic: 'ном',
                      initialLatin: 'nom',
                      onSubmit:
                          ({
                            required cyrillic,
                            required menksoft,
                            context,
                            explanation,
                            comment,
                            isPrimary = true,
                          }) async {
                            submitted = true;
                            submittedCyrillic = cyrillic;
                          },
                    ),
                  );
                },
                child: const Text('Open Dialog'),
              ),
            ),
          ),
        ),
      );

      // Open dialog
      await tester.tap(find.text('Open Dialog'));
      await tester.pumpAndSettle();

      expect(find.text('Хадгалах'), findsOneWidget);

      // Press Enter key
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(submitted, true);
      expect(submittedCyrillic, 'ном');
    });

    testWidgets(
      'Entering or pasting Mongolian Unicode into Latin field converts to Latin',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (ctx) => AddEditWordDialog(
                        title: 'Үг нэмэх',
                        initialCyrillic: 'монгол',
                        onSubmit:
                            ({
                              required cyrillic,
                              required menksoft,
                              context,
                              explanation,
                              comment,
                              isPrimary = true,
                            }) async {},
                      ),
                    );
                  },
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Dialog'));
        await tester.pumpAndSettle();

        final latinField = find.widgetWithText(TextField, 'Латин галиг');
        expect(latinField, findsOneWidget);

        // Verify helper text is displayed
        expect(
          find.text('Энд монгол бичвэр (Юникод) буулгаж болно'),
          findsOneWidget,
        );

        // Verify Paste button is present
        final pasteButton = find.byTooltip('Буулгах');
        expect(pasteButton, findsOneWidget);

        // Mock clipboard getData
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (MethodCall methodCall) async {
            if (methodCall.method == 'Clipboard.getData') {
              return const <String, dynamic>{'text': '   ᠮᠣᠩᠭᠣᠯ   '};
            }
            return null;
          },
        );

        await tester.tap(pasteButton);
        await tester.pumpAndSettle();

        // Should automatically convert to Latin and trim outer whitespace
        final textFieldWidget = tester.widget<TextField>(latinField);
        expect(textFieldWidget.controller?.text, 'mqNgql');
      },
    );

    testWidgets(
      'AddEditWordDialog Latin field does not have hint text when selected/focused',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (ctx) => AddEditWordDialog(
                        title: 'Үг нэмэх',
                        initialCyrillic: 'ном',
                        onSubmit:
                            ({
                              required cyrillic,
                              required menksoft,
                              context,
                              explanation,
                              comment,
                              isPrimary = true,
                            }) async {},
                      ),
                    );
                  },
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Dialog'));
        await tester.pumpAndSettle();

        final latinFieldFinder = find.widgetWithText(TextField, 'Латин галиг');
        expect(latinFieldFinder, findsOneWidget);

        // Autofocused, so it has focus and hint text should be null
        TextField latinField = tester.widget<TextField>(latinFieldFinder);
        expect(latinField.decoration?.hintText, isNull);

        // Unfocus
        latinField.focusNode?.unfocus();
        await tester.pumpAndSettle();

        latinField = tester.widget<TextField>(latinFieldFinder);
        expect(
          latinField.decoration?.hintText,
          'q=o, w=wa, v=u, o=oe, u=ue, E=ee',
        );
      },
    );

    testWidgets(
      'DesktopButton inside SelectionArea uses SystemMouseCursors.click and disables selection',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SelectionArea(
                child: DesktopButton(onPressed: () {}, label: 'Тест товч'),
              ),
            ),
          ),
        );

        // Find the MouseRegion within DesktopButton
        final mouseRegionFinder = find.descendant(
          of: find.byType(DesktopButton),
          matching: find.byType(MouseRegion),
        );
        expect(mouseRegionFinder, findsOneWidget);
        final mouseRegion = tester.widget<MouseRegion>(mouseRegionFinder);
        expect(mouseRegion.cursor, SystemMouseCursors.click);

        // SelectionContainer should be disabled around the button
        final selectionContainerFinder = find.descendant(
          of: find.byType(DesktopButton),
          matching: find.byType(SelectionContainer),
        );
        expect(selectionContainerFinder, findsOneWidget);
      },
    );

    testWidgets(
      'AddEditWordDialog supports vertically scrollable long text/abbreviations',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (ctx) => AddEditWordDialog(
                        title: 'Урт товчлол нэмэх',
                        initialCyrillic: 'БНМАУ',
                        initialLatin: 'b.n.m.a.u.',
                        onSubmit:
                            ({
                              required cyrillic,
                              required menksoft,
                              context,
                              explanation,
                              comment,
                              isPrimary = true,
                            }) async {},
                      ),
                    );
                  },
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Dialog'));
        await tester.pumpAndSettle();

        // Should contain the keyboard button
        expect(find.byTooltip('Товчлуур харах'), findsOneWidget);

        final scrollbarFinder = find.byType(Scrollbar);
        expect(scrollbarFinder, findsOneWidget);

        // Mongol preview should have a vertical SingleChildScrollView inside the Scrollbar
        final verticalScrollFinder = find.descendant(
          of: scrollbarFinder,
          matching: find.byType(SingleChildScrollView),
        );
        expect(verticalScrollFinder, findsOneWidget);
        final scrollWidget = tester.widget<SingleChildScrollView>(
          verticalScrollFinder,
        );
        expect(scrollWidget.scrollDirection, Axis.vertical);

        // MongolText should be rendered inside
        expect(find.byType(MongolText), findsOneWidget);
      },
    );

    testWidgets('Convert button state transitions: dirty vs up-to-date', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(1280, 800);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();

      final inputFinder = find.byType(TextField);
      // Initially input is empty -> Convert button is disabled
      final convertBtn = find.widgetWithText(DesktopButton, 'Хөрвүүлэх');
      expect(convertBtn, findsOneWidget);
      final initialButton = tester.widget<DesktopButton>(convertBtn);
      expect(initialButton.onPressed, isNull);

      // Enter text
      await tester.enterText(inputFinder, 'сайн байна уу');
      await tester.pumpAndSettle();

      // Now dirty -> Convert button is enabled with label 'Хөрвүүлэх'
      final enabledButton = tester.widget<DesktopButton>(convertBtn);
      expect(enabledButton.onPressed, isNotNull);
      expect(enabledButton.label, 'Хөрвүүлэх');
    });

    testWidgets(
      'DictionaryBrowseView renders guest-friendly suggest button and hides moderator controls when not logged in',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: DictionaryBrowseView(
                serverUrl: 'http://localhost:8080',
                authToken: null,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Search toolbar is present
        expect(find.text('Толь бичиг хайх & шалгах'), findsOneWidget);
        expect(find.text('Хайх'), findsOneWidget);

        // Moderator exclusive controls are not shown
        expect(find.text('Шинэ хувилбар нэмэх'), findsNothing);
        expect(find.text('Толь бичигт бүртгэх'), findsNothing);
        expect(find.textContaining('Өмнөх түүх:'), findsNothing);
      },
    );

    testWidgets(
      'ModeratorPage renders streamlined subheader with queue tabs and refresh',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: ModeratorPage(
                serverUrl: 'http://localhost:8080',
                authToken: 'mock-token',
                moderatorId: 'mod@example.com',
              ),
            ),
          ),
        );
        await tester.pump();

        // Queue switcher tabs and refresh button are rendered
        expect(find.text('Хянагдах саналууд'), findsOneWidget);
        expect(find.text('Дутуу үгс'), findsOneWidget);
        expect(find.byIcon(Icons.refresh), findsOneWidget);

        // Obsolete / redundant controls are not rendered for non-admin moderator
        expect(find.text('Бааз татах (.db)'), findsNothing);
        expect(find.text('Админ нэмэх'), findsNothing);
        expect(find.text('Үг нэмэх'), findsNothing);
        expect(find.textContaining('Товчлуур:'), findsNothing);
        expect(find.byIcon(Icons.cloud_download_outlined), findsNothing);
      },
    );

    testWidgets(
      'ModeratorPage shows database download button only when isAdmin is true',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: ModeratorPage(
                serverUrl: 'http://localhost:8080',
                authToken: 'mock-admin-token',
                isAdmin: true,
                moderatorId: 'admin@example.com',
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Бааз татах (.db)'), findsOneWidget);
      },
    );

    testWidgets(
      'Output panel footer hides color legend on empty state and hides explanation text',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1280, 800);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(const MyApp());
        await tester.pumpAndSettle();

        // Footer color dots should NOT be visible when no words are converted
        expect(find.text('Олон утгатай'), findsNothing);
        expect(find.text('Тольд үгүй'), findsNothing);

        // Explanation text should be completely removed
        expect(find.textContaining('Үг дээр товшиж утга сонгох'), findsNothing);

        // Right-aligned font resizer is still present in the footer
        expect(find.text('26pt'), findsOneWidget);
      },
    );

    testWidgets(
      'Split copy button has dropdown menu for Unicode and Menksoft code choices',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1280, 800);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(const MyApp());
        await tester.pumpAndSettle();

        // Main copy label is present
        expect(find.text('Хуулах'), findsOneWidget);
        expect(find.text('⌘C'), findsOneWidget);

        // Down arrow icon is present
        final dropdownArrow = find.byIcon(Icons.arrow_drop_down);
        expect(dropdownArrow, findsOneWidget);

        // Tap dropdown arrow to open popup menu
        await tester.tap(dropdownArrow);
        await tester.pumpAndSettle();

        // Choices are rendered
        expect(find.text('Юникод (Unicode)'), findsOneWidget);
        expect(find.text('Menksoft код'), findsOneWidget);

        // Select Menksoft
        await tester.tap(find.text('Menksoft код'));
        await tester.pumpAndSettle();

        // Re-open menu to confirm selection
        await tester.tap(dropdownArrow);
        await tester.pumpAndSettle();
        expect(find.text('Menksoft код'), findsOneWidget);
      },
    );

    testWidgets(
      'First-time Convert prompt shows PrivacySettingsDialog and persists selection',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1280, 800);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        // Empty SharedPreferences -> privacy preference is null
        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(const MyApp());
        await tester.pumpAndSettle();

        final inputFinder = find.byType(TextField);
        await tester.enterText(inputFinder, 'сайн байна уу');
        await tester.pumpAndSettle();

        // Tap Convert
        final convertBtn = find.widgetWithText(DesktopButton, 'Хөрвүүлэх');
        await tester.tap(convertBtn);
        await tester.pumpAndSettle();

        // Privacy dialog should appear
        expect(find.text('Нууцлалын сонголт'), findsOneWidget);
        expect(
          find.text('Үл мэдэгдэх үгийн утгын орчныг хадгалах'),
          findsOneWidget,
        );
        expect(find.text('Утгын орчныг хадгалахгүй'), findsOneWidget);

        // Select "Don't save context"
        await tester.tap(find.text('Утгын орчныг хадгалахгүй'));
        await tester.pumpAndSettle();

        // Confirm
        await tester.tap(find.text('Сонгоод үргэлжлүүлэх'));
        await tester.pumpAndSettle();

        // Dialog closes and choice is persisted
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('cyrillic_converter_save_context'), false);
      },
    );

    testWidgets(
      'Settings button in header opens PrivacySettingsDialog and allows toggling preference',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1280, 800);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({
          'cyrillic_converter_save_context': true,
        });
        await tester.pumpWidget(const MyApp());
        await tester.pumpAndSettle();

        // Settings button in header
        final settingsBtn = find.byTooltip('Нууцлал ба тохиргоо');
        expect(settingsBtn, findsOneWidget);

        await tester.tap(settingsBtn);
        await tester.pumpAndSettle();

        expect(find.text('Нууцлал ба тохиргоо'), findsOneWidget);
        expect(find.text('Цуцлах'), findsOneWidget);
        expect(find.text('Хадгалах'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(PrivacySettingsDialog),
            matching: find.text('v$appVersion'),
          ),
          findsOneWidget,
        );

        // Switch to "Don't save context"
        await tester.tap(find.text('Утгын орчныг хадгалахгүй'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Хадгалах'));
        await tester.pumpAndSettle();

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('cyrillic_converter_save_context'), false);
      },
    );

    testWidgets(
      'AddEditWordDialog pre-fills deletable context and submits separately from explanation',
      (tester) async {
        String? submittedContext;
        String? submittedExplanation;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (ctx) => AddEditWordDialog(
                        title: 'Үл мэдэгдэх үг: "тест"',
                        initialCyrillic: 'тест',
                        initialLatin: 'test',
                        initialContext: 'Энэ бол тест өгүүлбэр мөн',
                        onSubmit:
                            ({
                              required cyrillic,
                              required menksoft,
                              context,
                              explanation,
                              comment,
                              isPrimary = true,
                            }) async {
                              submittedContext = context;
                              submittedExplanation = explanation;
                            },
                      ),
                    );
                  },
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Dialog'));
        await tester.pumpAndSettle();

        // Verify pre-filled context is displayed
        expect(find.text('Энэ бол тест өгүүлбэр мөн'), findsOneWidget);
        expect(find.byTooltip('Утгын орчныг устгах'), findsOneWidget);

        // Enter explanation
        final explanationFinder = find.widgetWithText(
          TextField,
          'Тайлбар (заавал биш)',
        );
        await tester.enterText(explanationFinder, 'туршилтын үг');
        await tester.pumpAndSettle();

        // Click Delete button on context
        await tester.tap(find.byTooltip('Утгын орчныг устгах'));
        await tester.pumpAndSettle();

        // Context is deleted
        expect(
          find.text('Утгын орчин илгээгдэхгүй (устгасан)'),
          findsOneWidget,
        );
        expect(find.text('Буцаах'), findsOneWidget);

        // Submit
        await tester.tap(find.text('Илгээх'));
        await tester.pumpAndSettle();

        // Context should be null, explanation should be preserved
        expect(submittedContext, isNull);
        expect(submittedExplanation, 'туршилтын үг');
      },
    );

    testWidgets(
      'Mobile screen width < 600px renders SegmentedButton and suppresses DesktopStatusBar',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(const MyApp());
        await tester.pumpAndSettle();

        // Expect SegmentedButton with two tabs
        expect(find.byType(SegmentedButton<int>), findsOneWidget);
        expect(find.text('Кирилл бичих'), findsOneWidget);

        // Expect DesktopStatusBar to be suppressed on mobile
        expect(find.byType(DesktopStatusBar), findsNothing);
      },
    );

    testWidgets(
      'Tapping segments in mobile view switches active tab and retains IndexedStack state',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        SharedPreferences.setMockInitialValues({});
        await tester.pumpWidget(const MyApp());
        await tester.pumpAndSettle();

        // Enter text into Cyrillic input field
        final inputFinder = find.byType(TextField);
        await tester.enterText(inputFinder, 'сайн байна уу');
        await tester.pumpAndSettle();

        // Verify initial tab is 0 (Cyrillic)
        final indexedStackFinder = find.byType(IndexedStack);
        expect(indexedStackFinder, findsOneWidget);
        final initialStack = tester.widget<IndexedStack>(indexedStackFinder);
        expect(initialStack.index, 0);

        // Tap the Mongolian tab segment
        final mongolTabFinder = find.textContaining('бичиг');
        await tester.tap(mongolTabFinder);
        await tester.pumpAndSettle();

        // Stack index is now 1 (Mongolian Output)
        final updatedStack = tester.widget<IndexedStack>(indexedStackFinder);
        expect(updatedStack.index, 1);

        // "Засах" button is visible in output footer
        final editButtonFinder = find.widgetWithText(DesktopButton, 'Засах');
        expect(editButtonFinder, findsOneWidget);

        // Tap "Засах" to return to Cyrillic Input
        await tester.tap(editButtonFinder);
        await tester.pumpAndSettle();

        final backStack = tester.widget<IndexedStack>(indexedStackFinder);
        expect(backStack.index, 0);

        // Text is preserved in input field!
        expect(find.text('сайн байна уу'), findsOneWidget);
      },
    );

    testWidgets(
      'Clicking Convert on mobile converts and transitions active tab to Mongolian view',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        HttpOverrides.global = _MockConvertHttpOverrides();
        addTearDown(() {
          HttpOverrides.global = null;
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        // Pre-set save context preference so privacy dialog does not block
        SharedPreferences.setMockInitialValues({
          'cyrillic_converter_save_context': true,
        });

        await tester.pumpWidget(const MyApp());
        await tester.pumpAndSettle();

        final inputFinder = find.byType(TextField);
        await tester.enterText(inputFinder, 'сайн');
        await tester.pumpAndSettle();

        final convertButton = find.widgetWithText(DesktopButton, 'Хөрвүүлэх');
        expect(convertButton, findsOneWidget);

        await tester.tap(convertButton);
        await tester.pump();
        await tester.pumpAndSettle();

        final indexedStackFinder = find.byType(IndexedStack);
        final currentStack = tester.widget<IndexedStack>(indexedStackFinder);
        expect(currentStack.index, 1); // Automatically transitioned to tab 1!
      },
    );

    testWidgets(
      'Mobile ambiguity disambiguation opens modal bottom sheet with candidate options',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final testToken = Token(
          type: 'word',
          original: 'гол',
          options: [
            TokenOption(
              menksoft: LatinIme.latinToMenksoft('gqle'),
              isDefault: true,
              explanation: 'гол мөрөн (river)',
            ),
            TokenOption(
              menksoft: LatinIme.latinToMenksoft('gqwl'),
              isDefault: false,
              explanation: 'төв гол (center)',
            ),
          ],
        );

        int? selectedIdx;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return ElevatedButton(
                    onPressed: () {
                      showModalBottomSheet<int>(
                        context: context,
                        backgroundColor: const Color(0xFFF8F9FA),
                        builder: (sheetContext) {
                          return SafeArea(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('Кирилл: ${testToken.original}'),
                                ...testToken.options.asMap().entries.map((
                                  entry,
                                ) {
                                  return ListTile(
                                    title: Text(
                                      LatinIme.menksoftToLatin(
                                        entry.value.menksoft,
                                      ),
                                    ),
                                    subtitle: Text(
                                      entry.value.explanation ?? '',
                                    ),
                                    onTap: () {
                                      Navigator.pop(sheetContext, entry.key);
                                    },
                                  );
                                }),
                              ],
                            ),
                          );
                        },
                      ).then((val) {
                        selectedIdx = val;
                      });
                    },
                    child: const Text('Open Ambiguity Sheet'),
                  );
                },
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Ambiguity Sheet'));
        await tester.pumpAndSettle();

        expect(find.text('Кирилл: гол'), findsOneWidget);
        expect(find.text('гол мөрөн (river)'), findsOneWidget);
        expect(find.text('төв гол (center)'), findsOneWidget);

        // Tap candidate option 1
        await tester.tap(find.text('төв гол (center)'));
        await tester.pumpAndSettle();

        expect(selectedIdx, 1);
      },
    );

    testWidgets(
      'AddEditWordDialog renders separate comment field and allows text-only error reports',
      (tester) async {
        String? submittedComment;
        String? submittedMenksoft;
        bool submitted = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (ctx) => AddEditWordDialog(
                        title: 'Алдаа мэдээлэх',
                        initialCyrillic: 'алдаа',
                        showCommentField: true,
                        allowEmptyMenksoftWhenCommentProvided: true,
                        submitButtonText: 'Илгээх',
                        onSubmit:
                            ({
                              required cyrillic,
                              required menksoft,
                              context,
                              explanation,
                              comment,
                              isPrimary = true,
                            }) async {
                              submitted = true;
                              submittedMenksoft = menksoft;
                              submittedComment = comment;
                            },
                      ),
                    );
                  },
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Dialog'));
        await tester.pumpAndSettle();

        // The separate moderator comment field should be rendered
        final commentFinder = find.widgetWithText(
          TextField,
          'Модераторт илгээх тайлбар / Алдааны мэдээлэл (заавал биш)',
        );
        expect(commentFinder, findsOneWidget);

        // Enter text in comment field without providing any Latin/Menksoft
        await tester.enterText(commentFinder, 'Энэ үгийн галиг буруу байна');
        await tester.pumpAndSettle();

        // Submit should succeed as a text-only report
        await tester.tap(find.text('Илгээх'));
        await tester.pumpAndSettle();

        expect(submitted, isTrue);
        expect(submittedMenksoft, isEmpty);
        expect(submittedComment, 'Энэ үгийн галиг буруу байна');
      },
    );

    testWidgets(
      'AddEditWordDialog renders primary checkbox and passes isPrimary on submit',
      (tester) async {
        bool? submittedPrimary;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (ctx) => AddEditWordDialog(
                        title: 'Үг нэмэх',
                        initialCyrillic: 'ном',
                        initialLatin: 'nom',
                        showPrimaryCheckbox: true,
                        initialIsPrimary: false,
                        submitButtonText: 'Хадгалах',
                        onSubmit:
                            ({
                              required cyrillic,
                              required menksoft,
                              context,
                              explanation,
                              comment,
                              isPrimary = true,
                            }) async {
                              submittedPrimary = isPrimary;
                            },
                      ),
                    );
                  },
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Dialog'));
        await tester.pumpAndSettle();

        expect(find.text('Үндсэн утга болгох'), findsOneWidget);

        // Tap the checkbox to toggle it to true
        await tester.tap(find.text('Үндсэн утга болгох'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Хадгалах'));
        await tester.pumpAndSettle();

        expect(submittedPrimary, isTrue);
      },
    );

    testWidgets(
      'DesktopHeader handles empty email without RangeError and respects isModerator',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  DesktopHeader(
                    activeTab: DesktopNavTab.converter,
                    onTabChanged: (_) {},
                    isRestoringSession: false,
                    isLoggedIn: true,
                    isModerator: false,
                    currentUser: const {'id': 'u1', 'email': ''},
                    onLoginPressed: () {},
                    onLogoutPressed: () {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('U'), findsOneWidget);
        expect(find.text('Шүүгч'), findsNothing);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  DesktopHeader(
                    activeTab: DesktopNavTab.converter,
                    onTabChanged: (_) {},
                    isRestoringSession: false,
                    isLoggedIn: true,
                    isModerator: true,
                    moderatorBadgeCount: 5,
                    currentUser: const {'id': 'm1', 'email': 'mod@test.com'},
                    onLoginPressed: () {},
                    onLogoutPressed: () {},
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('M'), findsOneWidget);
        expect(find.text('Шүүгч'), findsOneWidget);
        expect(find.text('5'), findsOneWidget);
      },
    );

    testWidgets(
      'AddEditWordDialog handles unmapped Mongolian Unicode without freezing and does not submit on Enter in comment field',
      (tester) async {
        bool submitted = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (ctx) => AddEditWordDialog(
                        title: 'Тест',
                        initialCyrillic: 'ном',
                        showCommentField: true,
                        onSubmit:
                            ({
                              required cyrillic,
                              required menksoft,
                              context,
                              explanation,
                              comment,
                              isPrimary = true,
                            }) async {
                              submitted = true;
                            },
                      ),
                    );
                  },
                  child: const Text('Open Dialog'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Dialog'));
        await tester.pumpAndSettle();

        // Enter Mongolian Unicode containing unmapped punctuation U+1803 (᠃)
        final latinFinder = find.widgetWithText(TextField, 'Латин галиг');
        await tester.enterText(latinFinder, 'ᠨᠣᠮ᠃');
        await tester.pumpAndSettle();

        // Should convert 'ᠨᠣᠮ' to 'nqm' and leave '᠃' without looping/freezing
        final latinField = tester.widget<TextField>(latinFinder);
        expect(latinField.controller?.text, 'nqm᠃');

        // Focus multi-line comment field and press Enter -> must NOT submit dialog
        final commentFinder = find.widgetWithText(
          TextField,
          'Модераторт илгээх тайлбар / Алдааны мэдээлэл (заавал биш)',
        );
        await tester.tap(commentFinder);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(submitted, isFalse);
        expect(find.text('Тест'), findsOneWidget);
      },
    );

    testWidgets(
      'EditSuggestionDialog defaults to add_secondary without explicit target, replace with explicit target, and clears ECK note',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1280, 900);
        final mockOverrides = _RoutingMockHttpOverrides({
          'GET /admin/words/check': (_) => _MockResponse(
            200,
            jsonEncode({
              'cyrillic': 'ном',
              'exists': true,
              'definitions': [
                {'menksoft': 'menk_existing', 'isDefault': true},
              ],
              'rejectionHistory': [],
            }),
          ),
        });
        HttpOverrides.global = mockOverrides;
        addTearDown(() {
          HttpOverrides.global = null;
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        String? savedAction;
        String? savedExplanation;

        // 1. ECK import suggestion without explicitTargetMenksoft -> defaults to add_secondary and clears ECK note
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return Center(
                    child: Column(
                      children: [
                        ElevatedButton(
                          onPressed: () {
                            showDialog(
                              context: context,
                              builder: (_) => EditSuggestionDialog(
                                initialCyrillic: 'ном',
                                initialMenksoft: LatinIme.latinToMenksoft(
                                  'nom',
                                ),
                                initialExplanation: 'ECK толь (1:1)',
                                submittedBy: 'eck_import',
                                selectedTargetMenksoft: 'menk_existing',
                                serverUrl: 'http://localhost:8080',
                                onSave:
                                    ({
                                      required cyrillic,
                                      required menksoft,
                                      explanation,
                                      required andApprove,
                                      action = 'add_primary',
                                      targetMenksoft,
                                    }) async {
                                      savedAction = action;
                                      savedExplanation = explanation;
                                    },
                              ),
                            );
                          },
                          child: const Text('Open 1'),
                        ),
                        ElevatedButton(
                          onPressed: () {
                            showDialog(
                              context: context,
                              builder: (_) => EditSuggestionDialog(
                                initialCyrillic: 'ном',
                                initialMenksoft: LatinIme.latinToMenksoft(
                                  'nom',
                                ),
                                explicitTargetMenksoft: 'menk_existing',
                                serverUrl: 'http://localhost:8080',
                                onSave:
                                    ({
                                      required cyrillic,
                                      required menksoft,
                                      explanation,
                                      required andApprove,
                                      action = 'add_primary',
                                      targetMenksoft,
                                    }) async {
                                      savedAction = action;
                                    },
                              ),
                            );
                          },
                          child: const Text('Open 2'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open 1'));
        await tester.pumpAndSettle();

        expect(
          find.text('Импортын мэдээлэл (Толь бичигт хуулагдахгүй):'),
          findsOneWidget,
        );
        expect(find.text('ECK толь (1:1)'), findsOneWidget);

        await tester.tap(find.text('Хадгалаад батлах'));
        await tester.pumpAndSettle();

        // Homonym note prompt opens cleanly (without overflow) when adding new variant with empty note
        expect(find.text('Ялгах тэмдэглэл шаардлагатай'), findsOneWidget);
        await tester.tap(find.text('Тэмдэглэлгүй үргэлжлүүлэх'));
        await tester.pumpAndSettle();

        expect(savedAction, 'add_secondary');
        expect(savedExplanation, '');

        // 2. Suggestion with explicitTargetMenksoft -> defaults to replace
        savedAction = null;
        await tester.tap(find.text('Open 2'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Хадгалаад батлах'));
        await tester.pumpAndSettle();
        expect(savedAction, 'replace');
      },
    );

    testWidgets(
      'ModeratorPage shows total missing badge, guards double reject, and shows error on 404 delete',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1280, 900);
        final rejectCompleter = Completer<void>();
        var rejectCallCount = 0;

        final mockOverrides = _RoutingMockHttpOverrides({
          'GET /admin/missing': (_) => _MockResponse(
            200,
            jsonEncode({
              'missing': [
                {'id': 1, 'cyrillic': 'дутууүг', 'frequency': 5},
              ],
              'total': 42,
            }),
          ),
          'GET /admin/suggestions': (_) => _MockResponse(
            200,
            jsonEncode({
              'suggestions': [
                {
                  'id': 10,
                  'cyrillic': 'эхнийүг',
                  'menksoft_code': 'menk_1',
                  'submitted_by': 'u1',
                },
                {
                  'id': 11,
                  'cyrillic': 'хоёрдахьүг',
                  'menksoft_code': 'menk_2',
                  'submitted_by': 'u2',
                },
              ],
              'total': 2,
            }),
          ),
          'GET /admin/words/check': (_) => _MockResponse(
            200,
            jsonEncode({
              'cyrillic': 'эхнийүг',
              'exists': true,
              'definitions': [
                {'menksoft': 'menk_existing', 'isDefault': true},
              ],
              'rejectionHistory': [],
            }),
          ),
          'POST /admin/suggestions/reject': (_) async {
            rejectCallCount++;
            await rejectCompleter.future;
            return _MockResponse(200, jsonEncode({'success': true}));
          },
          'POST /admin/definitions/delete': (_) => _MockResponse(
            404,
            jsonEncode({
              'success': false,
              'deleted': false,
              'error': 'Definition not found',
            }),
          ),
        });
        HttpOverrides.global = mockOverrides;
        addTearDown(() {
          HttpOverrides.global = null;
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: ModeratorPage(
                serverUrl: 'http://localhost:8080',
                authToken: 'mod-token',
                moderatorId: 'mod1',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Missing words tab badge should show total (42) rather than list length (1)
        expect(find.text('42'), findsOneWidget);
        expect(find.text('эхнийүг'), findsOneWidget);

        // Attempt delete definition -> server returns 404 -> error SnackBar shown
        await tester.tap(find.byTooltip('Устгах'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Устгах').last);
        await tester.pumpAndSettle();
        expect(find.textContaining('Устгаж чадсангүй'), findsOneWidget);

        // Press hotkey '2' twice rapidly before first reject finishes -> only 1 POST fires
        await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
        await tester.pump();
        expect(rejectCallCount, 1);
        // Second item must not be prematurely skipped while in flight
        expect(find.text('эхнийүг'), findsOneWidget);

        rejectCompleter.complete();
        await tester.pumpAndSettle();

        // First suggestion removed cleanly, second suggestion now shown
        expect(find.text('хоёрдахьүг'), findsOneWidget);
        expect(find.text('Санал 1 / 1'), findsOneWidget);
      },
    );

    testWidgets(
      'Reject menu button and custom reason dialog work on suggestions and missing words tabs',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 900);
        tester.view.devicePixelRatio = 1.0;

        final mockOverrides = _RoutingMockHttpOverrides({
          'GET /admin/missing': (_) => _MockResponse(
            200,
            jsonEncode({
              'missing': [
                {'id': 1, 'cyrillic': 'алдагдсанүг', 'frequency': 5},
              ],
              'total': 1,
            }),
          ),
          'GET /admin/suggestions': (_) => _MockResponse(
            200,
            jsonEncode({
              'suggestions': [
                {
                  'id': 20,
                  'cyrillic': 'саналүг',
                  'menksoft_code': 'menk_20',
                  'submitted_by': 'u1',
                },
                {
                  'id': 21,
                  'cyrillic': 'дараагийнүг',
                  'menksoft_code': 'menk_21',
                  'submitted_by': 'u2',
                },
              ],
              'total': 2,
            }),
          ),
          'GET /admin/words/check': (url) => _MockResponse(
            200,
            jsonEncode({
              'cyrillic': url.queryParameters['cyrillic'] ?? '',
              'exists': false,
              'definitions': [],
              'rejectionHistory': [],
            }),
          ),
          'POST /admin/suggestions/reject': (_) =>
              _MockResponse(200, jsonEncode({'success': true})),
          'POST /admin/missing/reject': (_) =>
              _MockResponse(200, jsonEncode({'success': true})),
        });
        HttpOverrides.global = mockOverrides;
        addTearDown(() {
          HttpOverrides.global = null;
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: ModeratorPage(
                serverUrl: 'http://localhost:8080',
                authToken: 'mod-token',
                moderatorId: 'mod1',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Single consolidated danger menu button replaces the two separate buttons
        expect(find.text('Татгалзах'), findsOneWidget);
        expect(find.text('Кирилл алдаатай'), findsNothing);
        expect(find.text('Үг биш'), findsNothing);

        // Open menu and verify items
        await tester.tap(find.text('Татгалзах'));
        await tester.pumpAndSettle();
        expect(find.text('Кирилл бичгийн алдаатай'), findsOneWidget);
        expect(find.text('Кирилл үг биш'), findsOneWidget);
        expect(find.text('Бусад шалтгаан...'), findsOneWidget);

        // Open custom reason dialog from menu
        await tester.tap(find.text('Бусад шалтгаан...'));
        await tester.pumpAndSettle();
        expect(find.text('Татгалзах шалтгаан'), findsOneWidget);

        // Whitespace-only input does not submit on Enter
        await tester.enterText(find.byType(TextField), '   ');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(find.text('Татгалзах шалтгаан'), findsOneWidget);
        expect(
          mockOverrides.capturedBodies['POST /admin/suggestions/reject'],
          isNull,
        );

        // Esc cancels dialog without sending a request
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('Татгалзах шалтгаан'), findsNothing);
        expect(
          mockOverrides.capturedBodies['POST /admin/suggestions/reject'],
          isNull,
        );

        // Hotkey 'R' opens custom reason dialog; typing '2'/'3'/'r' does not trigger page shortcuts
        await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
        await tester.pumpAndSettle();
        expect(find.text('Татгалзах шалтгаан'), findsOneWidget);

        await tester.enterText(find.byType(TextField), '  Давхардсан 23r  ');
        await tester.pump();
        expect(
          mockOverrides.capturedBodies['POST /admin/suggestions/reject'],
          isNull,
        );

        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();

        final sugBodies =
            mockOverrides.capturedBodies['POST /admin/suggestions/reject']!;
        expect(sugBodies, hasLength(1));
        final sugPayload = jsonDecode(sugBodies.first) as Map<String, dynamic>;
        expect(sugPayload['id'], 20);
        expect(sugPayload['reason'], 'Давхардсан 23r');
        expect(find.text('дараагийнүг'), findsOneWidget);

        // Verify Missing Words tab also uses the consolidated menu button and custom reason dialog
        await tester.tap(find.text('Дутуу үгс'));
        await tester.pumpAndSettle();
        expect(find.text('алдагдсанүг'), findsOneWidget);
        expect(find.text('Татгалзах'), findsOneWidget);
        expect(find.text('Кирилл алдаатай'), findsNothing);
        expect(find.text('Үг биш'), findsNothing);

        await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
        await tester.pumpAndSettle();
        expect(find.text('Татгалзах шалтгаан'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'Түр зуурын нэр');
        await tester.pump();
        await tester.tap(find.text('Татгалзах').last);
        await tester.pumpAndSettle();

        final missingBodies =
            mockOverrides.capturedBodies['POST /admin/missing/reject']!;
        expect(missingBodies, hasLength(1));
        final missingPayload =
            jsonDecode(missingBodies.first) as Map<String, dynamic>;
        expect(missingPayload['cyrillic'], 'алдагдсанүг');
        expect(missingPayload['reason'], 'Түр зуурын нэр');
      },
    );
  });
}

class _MockResponse {
  final int statusCode;
  final String body;
  const _MockResponse(this.statusCode, this.body);
}

class _RoutingMockHttpOverrides extends HttpOverrides {
  final Map<String, FutureOr<_MockResponse> Function(Uri url)> routes;
  final Map<String, List<String>> capturedBodies = {};
  _RoutingMockHttpOverrides(this.routes);

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _RoutingMockHttpClient(routes, capturedBodies);
  }
}

class _RoutingMockHttpClient implements HttpClient {
  final Map<String, FutureOr<_MockResponse> Function(Uri url)> routes;
  final Map<String, List<String>> capturedBodies;
  _RoutingMockHttpClient(this.routes, this.capturedBodies);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    return _RoutingMockRequest(
      method.toUpperCase(),
      url,
      routes,
      capturedBodies,
    );
  }

  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);

  @override
  Future<HttpClientRequest> getUrl(Uri url) => openUrl('GET', url);

  @override
  void close({bool force = false}) {}
}

class _RoutingMockRequest implements HttpClientRequest {
  @override
  final String method;
  final Uri url;
  final Map<String, FutureOr<_MockResponse> Function(Uri url)> routes;
  final Map<String, List<String>> capturedBodies;
  final List<int> _bodyBytes = [];

  _RoutingMockRequest(this.method, this.url, this.routes, this.capturedBodies);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  bool followRedirects = false;

  @override
  int maxRedirects = 5;

  @override
  int contentLength = -1;

  @override
  bool persistentConnection = false;

  @override
  HttpHeaders get headers => _MockHttpHeaders();

  @override
  void add(List<int> data) {
    _bodyBytes.addAll(data);
  }

  @override
  Future addStream(Stream<List<int>> stream) async {
    await for (final chunk in stream) {
      _bodyBytes.addAll(chunk);
    }
  }

  @override
  Future<HttpClientResponse> close() async {
    final key = '$method ${url.path}';
    if (_bodyBytes.isNotEmpty) {
      capturedBodies.putIfAbsent(key, () => []).add(utf8.decode(_bodyBytes));
    }
    final handler = routes[key];
    final res = handler != null
        ? await handler(url)
        : const _MockResponse(404, '{"error":"not found"}');
    return _RoutingMockResponse(res.statusCode, res.body);
  }
}

class _RoutingMockResponse extends Stream<List<int>>
    implements HttpClientResponse {
  @override
  final int statusCode;
  final String responseBody;

  _RoutingMockResponse(this.statusCode, this.responseBody);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  String get reasonPhrase => statusCode == 200 ? 'OK' : 'Error';

  @override
  int get contentLength => utf8.encode(responseBody).length;

  @override
  bool get persistentConnection => false;

  @override
  bool get isRedirect => false;

  @override
  List<RedirectInfo> get redirects => const [];

  @override
  HttpHeaders get headers => _MockHttpHeaders();

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream.value(utf8.encode(responseBody)).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}

class _MockConvertHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _MockHttpClient();
  }
}

class _MockHttpClient implements HttpClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async {
    return _MockHttpClientRequest();
  }

  @override
  Future<HttpClientRequest> postUrl(Uri url) async {
    return _MockHttpClientRequest();
  }

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    return _MockHttpClientRequest();
  }

  @override
  void close({bool force = false}) {}
}

class _MockHttpClientRequest implements HttpClientRequest {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  bool followRedirects = false;

  @override
  int maxRedirects = 5;

  @override
  int contentLength = -1;

  @override
  bool persistentConnection = false;

  @override
  HttpHeaders get headers => _MockHttpHeaders();

  @override
  void add(List<int> data) {}

  @override
  Future addStream(Stream<List<int>> stream) async {
    await stream.drain();
  }

  @override
  Future<HttpClientResponse> close() async {
    return _MockHttpClientResponse();
  }
}

class _MockHttpHeaders implements HttpHeaders {
  final Map<String, List<String>> _headers = {
    'content-type': ['application/json; charset=utf-8'],
  };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _headers[name.toLowerCase()] = [value.toString()];
  }

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    _headers.putIfAbsent(name.toLowerCase(), () => []).add(value.toString());
  }

  @override
  void forEach(void Function(String name, List<String> values) action) {
    _headers.forEach(action);
  }

  @override
  List<String>? operator [](String name) => _headers[name.toLowerCase()];

  @override
  String? value(String name) {
    final list = _headers[name.toLowerCase()];
    if (list == null || list.isEmpty) {
      return null;
    }
    return list.first;
  }
}

class _MockHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  int get statusCode => 200;

  @override
  String get reasonPhrase => 'OK';

  @override
  int get contentLength => -1;

  @override
  bool get persistentConnection => false;

  @override
  bool get isRedirect => false;

  @override
  List<RedirectInfo> get redirects => const [];

  @override
  HttpHeaders get headers => _MockHttpHeaders();

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final responseBody = jsonEncode({
      'tokens': [
        {
          'type': 'word',
          'original': 'сайн',
          'options': [
            {
              'menksoft': '\uE2AC\uE281\uE2B5',
              'isDefault': true,
              'explanation': null,
            },
          ],
        },
      ],
    });
    return Stream.value(utf8.encode(responseBody)).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }
}
