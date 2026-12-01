import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';

void main() {
  testWidgets(
    'TypewriterAnimatedHint deletes character-by-character, types the next hint, loops, and hides while user types',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 300,
                  height: 44,
                  child: Stack(
                    alignment: AlignmentDirectional.centerStart,
                    children: [
                      TextField(controller: controller),
                      TypewriterAnimatedHint(
                        controller: controller,
                        hints: const ['مطاعم', 'صيدلية'],
                        initialHoldDuration: const Duration(milliseconds: 200),
                        holdDuration: const Duration(milliseconds: 200),
                        deletingCharDuration: const Duration(milliseconds: 20),
                        typingCharDuration: const Duration(milliseconds: 40),
                        emptyPauseDuration: const Duration(milliseconds: 50),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      // Initially shows full first Arabic phrase
      expect(find.text('مطاعم'), findsOneWidget);

      // Advance past initialHold (200ms) -> first character deleted -> 'مطاع'
      await tester.pump(const Duration(milliseconds: 205));
      expect(find.text('مطاع'), findsOneWidget);

      // Delete remaining 4 chars (4 * 20ms = 80ms) -> empty
      await tester.pump(const Duration(milliseconds: 85));
      expect(
        find.descendant(
          of: find.byType(TypewriterAnimatedHint),
          matching: find.text(''),
        ),
        findsOneWidget,
      );

      // Advance past emptyPause (50ms) -> first character of next phrase typed ('ص')
      await tester.pump(const Duration(milliseconds: 55));
      expect(find.text('ص'), findsOneWidget);

      // Finish typing remaining 5 chars of 'صيدلية' (5 * 40ms = 200ms)
      await tester.pump(const Duration(milliseconds: 210));
      expect(find.text('صيدلية'), findsOneWidget);

      // Typing into the TextField immediately hides the animated hint
      await tester.enterText(find.byType(TextField), 'كشري');
      await tester.pump();
      expect(find.text('صيدلية'), findsNothing);

      // Clearing text restores the hint cleanly
      controller.clear();
      await tester.pump();
      expect(find.text('صيدلية'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TypewriterAnimatedHint respects disableAnimations by rendering first hint statically',
    (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: TypewriterAnimatedHint(
                controller: controller,
                hints: const ['Search stores', 'Search pharmacies'],
                initialHoldDuration: const Duration(milliseconds: 50),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Search stores'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Search stores'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
