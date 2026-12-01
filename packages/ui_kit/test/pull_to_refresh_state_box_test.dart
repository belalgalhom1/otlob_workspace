import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';

void main() {
  testWidgets(
    'AppRefreshIndicator + PullToRefreshStateBox triggers onRefresh on empty state drag',
    (tester) async {
      var refreshCount = 0;
      final completer = Completer<void>();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AppRefreshIndicator(
              onRefresh: () {
                refreshCount++;
                return completer.future;
              },
              child: const PullToRefreshStateBox(
                child: Text('No items yet'),
              ),
            ),
          ),
        ),
      );

      expect(find.text('No items yet'), findsOneWidget);
      expect(refreshCount, 0);

      await tester.fling(
        find.text('No items yet'),
        const Offset(0, 300),
        1000,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(refreshCount, 1);

      completer.complete();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'AppRefreshIndicator renders branded colors in light and dark themes',
    (tester) async {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(brightness),
            theme: ThemeData(brightness: brightness),
            home: Scaffold(
              body: AppRefreshIndicator(
                onRefresh: () async {},
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: const [ListTile(title: Text('Row 1'))],
                ),
              ),
            ),
          ),
        );

        final indicator = tester.widget<RefreshIndicator>(
          find.byType(RefreshIndicator),
        );
        expect(indicator.color, AppColors.primary);
        expect(
          indicator.backgroundColor,
          brightness == Brightness.dark ? const Color(0xFF182235) : Colors.white,
        );
      }
    },
  );
}
