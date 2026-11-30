import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';

void main() {
  testWidgets(
    'NightSkyBackground renders behind UI in Dark Mode with pointer-events disabled and disposes cleanly',
    (tester) async {
      var tapped = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: NightSkyBackground(
            child: Scaffold(
              backgroundColor: Colors.transparent,
              body: Center(
                child: ElevatedButton(
                  onPressed: () => tapped = true,
                  child: const Text('Tap Foreground'),
                ),
              ),
            ),
          ),
        ),
      );

      // Sky canvas is painted behind foreground content inside IgnorePointer + RepaintBoundary
      final canvasFinder = find.byKey(const ValueKey('night_sky_canvas'));
      expect(canvasFinder, findsOneWidget);

      final ignorePointerFinder = find.ancestor(
        of: canvasFinder,
        matching: find.byType(IgnorePointer),
      );
      expect(ignorePointerFinder, findsWidgets);
      expect(
        tester.widget<IgnorePointer>(ignorePointerFinder.first).ignoring,
        isTrue,
      );

      expect(
        find.ancestor(
          of: canvasFinder,
          matching: find.byType(RepaintBoundary),
        ),
        findsWidgets,
      );

      // Advance across moon float (7s) and shooting star cycles without exceptions
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 4));

      // Foreground interactions remain completely unobstructed
      await tester.tap(find.text('Tap Foreground'));
      await tester.pump();
      expect(tapped, isTrue);

      // Unmount verifies clean Ticker & ValueNotifier disposal
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'NightSkyBackground returns child directly with zero sky canvas in Light Mode',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: const NightSkyBackground(
            child: Scaffold(
              body: Center(child: Text('Light Content')),
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.byKey(const ValueKey('night_sky_canvas')), findsNothing);
      expect(find.text('Light Content'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'NightSkyGlassSurface applies translucent dark glass surface, border, and BackdropFilter',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: NightSkyGlassSurface(
                padding: EdgeInsets.all(16),
                child: Text('Glass Card'),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Glass Card'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsOneWidget);

      final container = tester.widget<Container>(
        find.descendant(
          of: find.byType(NightSkyGlassSurface),
          matching: find.byType(Container),
        ),
      );
      final decoration = container.decoration as BoxDecoration?;
      expect(decoration?.color, NightSkyTokens.glassSurface);
      expect(
        (decoration?.border as Border?)?.top.color,
        NightSkyTokens.glassBorder,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
