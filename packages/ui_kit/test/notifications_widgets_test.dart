import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';

Widget _wrap({
  required Widget child,
  ThemeData? theme,
  TextDirection textDirection = TextDirection.ltr,
  double width = 390,
}) {
  return MaterialApp(
    theme: theme ?? AppTheme.lightTheme,
    home: Directionality(
      textDirection: textDirection,
      child: MediaQuery(
        data: MediaQueryData(size: Size(width, 844)),
        child: Scaffold(body: child),
      ),
    ),
  );
}

void main() {
  group('Notification UI Kit widgets', () {
    testWidgets('OtlobInboxFilterTabs toggles All/Unread and triggers actions in RTL 320px', (tester) async {
      bool? selectedUnread;
      var markAllCalled = 0;
      var deleteReadCalled = 0;
      var clearAllCalled = 0;

      await tester.pumpWidget(
        _wrap(
          width: 320,
          textDirection: TextDirection.rtl,
          child: OtlobInboxFilterTabs(
            unreadOnly: false,
            unreadCount: 12,
            allLabel: 'الكل',
            unreadLabel: 'غير مقروء',
            markAllReadLabel: 'تحديد الكل كمقروء',
            deleteReadLabel: 'حذف المقروءة',
            clearAllLabel: 'مسح الكل',
            hasItems: true,
            hasReadItems: true,
            onSelectUnreadOnly: (v) => selectedUnread = v,
            onMarkAllRead: () => markAllCalled++,
            onDeleteRead: () => deleteReadCalled++,
            onClearAll: () => clearAllCalled++,
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('12'), findsOneWidget);

      await tester.tap(find.text('غير مقروء'));
      await tester.pumpAndSettle();
      expect(selectedUnread, isTrue);

      await tester.tap(find.byIcon(Icons.done_all_rounded).first);
      await tester.pumpAndSettle();
      expect(markAllCalled, 1);

      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حذف المقروءة'));
      await tester.pumpAndSettle();
      expect(deleteReadCalled, 1);

      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('مسح الكل'));
      await tester.pumpAndSettle();
      expect(clearAllCalled, 1);
    });

    testWidgets('OtlobNotificationCard renders mark read, delete, meta chips, and smart actions', (tester) async {
      var markedRead = 0;
      var deleted = 0;
      var accepted = 0;
      var declined = 0;

      await tester.pumpWidget(
        _wrap(
          theme: ThemeData.dark(useMaterial3: true),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              OtlobNotificationCard(
                itemId: 'n1',
                title: 'New Dispatch Offer #ORD-442',
                body: 'Pickup from Downtown Pharmacy to Zamalek Tower.',
                timeLabel: '2m',
                icon: Icons.local_shipping_rounded,
                iconColor: AppColors.primary,
                categoryLabel: 'Dispatch',
                isRead: false,
                markReadTooltip: 'Mark as read',
                deleteTooltip: 'Delete',
                onMarkRead: () => markedRead++,
                onDelete: () => deleted++,
                metaChips: const [
                  OtlobNotificationMetaChip(
                    label: '48 EGP',
                    icon: Icons.payments_outlined,
                    color: AppColors.success,
                  ),
                  OtlobNotificationMetaChip(
                    label: '2.4 km',
                    icon: Icons.route_outlined,
                  ),
                ],
                actions: [
                  OtlobNotificationActionItem(
                    label: 'Accept',
                    icon: Icons.check_rounded,
                    isPrimary: true,
                    onPressed: () => accepted++,
                  ),
                  OtlobNotificationActionItem(
                    label: 'Decline',
                    icon: Icons.close_rounded,
                    isDestructive: true,
                    onPressed: () => declined++,
                  ),
                ],
              ),
            ],
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('48 EGP'), findsOneWidget);
      expect(find.text('2.4 km'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.done_rounded));
      await tester.pump();
      expect(markedRead, 1);

      await tester.tap(find.byIcon(Icons.delete_outline_rounded));
      await tester.pump();
      expect(deleted, 1);

      await tester.tap(find.text('Accept'));
      await tester.pump();
      expect(accepted, 1);

      await tester.tap(find.text('Decline'));
      await tester.pump();
      expect(declined, 1);
    });

    testWidgets('OtlobQuickReplySheet fills chip text, handles errors inline, and closes on success', (tester) async {
      String? sentText;
      var failFirst = true;

      await tester.pumpWidget(
        _wrap(
          child: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                showOtlobQuickReplySheet(
                  context: context,
                  title: 'Driver Kareem',
                  subtitle: 'Order #ORD-91',
                  incomingMessagePreview: 'I am at the gate now.',
                  composerHint: 'Write a quick reply...',
                  sendLabel: 'Send',
                  openChatLabel: 'Open chat',
                  quickSuggestions: const [
                    QuickReplyChipItem(
                      text: 'Coming right down',
                      icon: Icons.directions_walk,
                    ),
                  ],
                  onSend: (text) async {
                    sentText = text;
                    if (failFirst) {
                      failFirst = false;
                      return 'Network failed, please retry';
                    }
                    return null;
                  },
                );
              },
              child: const Text('Reply'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Coming right down'));
      await tester.pump();

      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(sentText, 'Coming right down');
      expect(find.text('Network failed, please retry'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Network failed, please retry'), findsNothing);
    });

    testWidgets('OtlobNotificationSettingsSheet toggles switches and renders disabled warning', (tester) async {
      bool? lastTicketVal;
      await tester.pumpWidget(
        _wrap(
          child: SingleChildScrollView(
            child: OtlobNotificationSettingsSheet(
              title: 'Notification Preferences',
              categoriesHeading: 'Categories',
              disabledBannerText: 'All alerts are muted while Push is disabled.',
              masterItem: OtlobNotificationSettingItem(
                id: 'push',
                icon: Icons.notifications_active_outlined,
                iconColor: AppColors.primary,
                title: 'Push Notifications',
                subtitle: 'Master switch',
                value: false,
                onChanged: (_) {},
              ),
              items: [
                OtlobNotificationSettingItem(
                  id: 'tickets',
                  icon: Icons.support_agent_outlined,
                  iconColor: AppColors.info,
                  title: 'Support Tickets',
                  subtitle: 'Replies on support requests',
                  value: true,
                  onChanged: (v) => lastTicketVal = v,
                ),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('All alerts are muted while Push is disabled.'), findsOneWidget);

      await tester.tap(find.text('Support Tickets'));
      await tester.pump();
      expect(lastTicketVal, isFalse);
    });
  });
}
