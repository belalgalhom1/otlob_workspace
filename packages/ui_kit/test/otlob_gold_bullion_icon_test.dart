import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';

void main() {
  testWidgets('OtlobGoldBullionIcon paints cleanly across sizes and modes',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              OtlobGoldBullionIcon(size: 16),
              OtlobGoldBullionIcon(size: 19),
              OtlobGoldBullionIcon(size: 48),
              OtlobGoldBullionIcon(
                size: 84,
                monochromeColor: Colors.grey,
                showSparkle: false,
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(OtlobGoldBullionIcon), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('OtlobNotificationCard renders custom gold bullion iconWidget',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OtlobNotificationCard(
            itemId: 'coin-1',
            title: 'You earned 10 coins',
            body: 'From your recent order',
            timeLabel: 'Just now',
            icon: Icons.stars_rounded,
            iconWidget: const OtlobGoldBullionIcon(size: 24),
            iconColor: AppColors.primary,
            isRead: false,
            actions: [
              OtlobNotificationActionItem(
                label: 'Coin History',
                iconWidget: const OtlobGoldBullionIcon(size: 16),
                isPrimary: true,
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(OtlobGoldBullionIcon), findsNWidgets(2));
    expect(find.byIcon(Icons.stars_rounded), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
