import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';

void main() {
  group('OfflineStatusBanner Widget', () {
    testWidgets('renders red offline banner with retry button when offline', (tester) async {
      bool retryTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OfflineStatusBanner(
              isOnline: false,
              offlineMessage: 'No Internet Connection',
              onRetry: () => retryTapped = true,
            ),
          ),
        ),
      );

      expect(find.text('No Internet Connection'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(retryTapped, isTrue);
    });

    testWidgets('transitions to green back online banner when connection is restored', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: OfflineStatusBanner(
              isOnline: false,
              offlineMessage: 'No Internet Connection',
              onlineMessage: 'Back Online',
            ),
          ),
        ),
      );

      expect(find.text('No Internet Connection'), findsOneWidget);

      // Transition to online
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: OfflineStatusBanner(
              isOnline: true,
              offlineMessage: 'No Internet Connection',
              onlineMessage: 'Back Online',
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.text('Back Online'), findsOneWidget);

      // Fast-forward past 2.2s toast delay + 300ms animation
      await tester.pump(const Duration(milliseconds: 2300));
      await tester.pump(const Duration(milliseconds: 350));

      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('renders Arabic localization properly without overflow', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: OfflineStatusBanner(
                isOnline: false,
              ),
            ),
          ),
        ),
      );

      expect(find.text('لا يوجد اتصال بالإنترنت'), findsOneWidget);
    });

    testWidgets('renders without underline and removes duplicate top padding during both Offline and Back Online states', (tester) async {
      double? childTopPadding;

      Widget buildApp(bool isOnline) => MediaQuery(
        data: const MediaQueryData(padding: EdgeInsets.only(top: 44)),
        child: MaterialApp(
          builder: (context, child) => OfflineStatusBanner(
            isOnline: isOnline,
            child: child ?? const SizedBox.shrink(),
          ),
          home: Builder(
            builder: (ctx) {
              childTopPadding = MediaQuery.paddingOf(ctx).top;
              return const Scaffold(body: SizedBox.shrink());
            },
          ),
        ),
      );

      await tester.pumpWidget(buildApp(false));

      final offlineText = tester.widget<Text>(find.text('No Internet Connection'));
      expect(offlineText.style?.decoration, TextDecoration.none);
      expect(
        find.ancestor(
          of: find.text('No Internet Connection'),
          matching: find.byType(Material),
        ),
        findsWidgets,
      );
      expect(childTopPadding, 0.0);

      // Transition to Back Online: banner stays visible for 2.2s, no underline, no top gap
      await tester.pumpWidget(buildApp(true));
      await tester.pump();

      final backOnlineText = tester.widget<Text>(find.text('Back Online'));
      expect(backOnlineText.style?.decoration, TextDecoration.none);
      expect(
        find.ancestor(
          of: find.text('Back Online'),
          matching: find.byType(Material),
        ),
        findsWidgets,
      );
      expect(childTopPadding, 0.0);

      // After 2.2s + 300ms hide animation, top safe area padding is restored cleanly
      await tester.pump(const Duration(milliseconds: 2300));
      await tester.pump(const Duration(milliseconds: 350));
      expect(childTopPadding, 44.0);
    });
  });
}
