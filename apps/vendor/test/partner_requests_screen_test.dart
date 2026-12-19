import 'package:api/api.dart';
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vendor/core/providers/notification_router.dart';
import 'package:vendor/features/vendors/presentation/partner_requests_screen.dart';

PartnerRequestItemDto _sampleRequest({
  PartnerRequestStatus status = PartnerRequestStatus.PENDING,
}) {
  return PartnerRequestItemDto((b) {
    b.id = 'pr-1';
    b.userId = 'cust-1';
    b.businessName = 'Nile Grill';
    b.firstName = 'Ahmed';
    b.lastName = 'El-Alfy';
    b.businessType = 'Restaurants';
    b.branchesCount = 3;
    b.roleInBusiness = PartnerBusinessRole.OWNER;
    b.hasTradeLicense = true;
    b.email = 'ahmed@store.com';
    b.mobileNumber = '+201097345351';
    b.storeLandline = '+20502345678';
    b.whatsappUpdates = true;
    b.notes = 'El Mansoura';
    b.status = status;
    b.createdAt = DateTime.utc(2026, 12, 19, 13, 0);
    b.updatedAt = DateTime.utc(2026, 12, 19, 13, 0);
  });
}

class _FakePartnerRequestsRepo implements SharedPartnerRequestsRepository {
  PartnerRequestItemDto current = _sampleRequest();
  PartnerRequestStatus? lastUpdatedStatus;

  @override
  Future<PaginatedPartnerRequestsResponseDto> listAllRequests({
    PartnerRequestStatus? status,
    int page = 1,
    int limit = 20,
  }) async {
    return PaginatedPartnerRequestsResponseDto((b) {
      b.items.replace([current]);
      b.total = 1;
      b.pendingCount = current.status == PartnerRequestStatus.PENDING ? 1 : 0;
      b.page = 1;
      b.limit = 20;
      b.totalPages = 1;
    });
  }

  @override
  Future<PartnerRequestItemDto> getRequestById(String id) async => current;

  @override
  Future<PartnerRequestItemDto> updateStatus(
    String id, {
    required PartnerRequestStatus status,
    String? adminNotes,
  }) async {
    lastUpdatedStatus = status;
    current = _sampleRequest(status: status);
    return current;
  }

  @override
  Future<List<PartnerRequestItemDto>> getMyRequests() async => [current];

  @override
  Future<PartnerRequestItemDto> submitRequest(CreatePartnerRequestDto dto) =>
      throw UnimplementedError();
}

void main() {
  test('NotificationRouter maps partner_request payload cleanly', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    container.read(notificationRouterProvider.notifier).handleTap({
      'kind': 'partner_request',
      'route': 'partner_requests',
      'requestId': 'pr-99',
    });

    final pending = container.read(notificationRouterProvider);
    expect(pending, isNotNull);
    expect(pending!.kind, 'partner_request');
    expect(pending.id, 'pr-99');
  });

  testWidgets(
    'PartnerRequestsScreen renders cleanly on 360px RTL, copies phone, and updates status in sheet',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text']?.toString();
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      final fakeRepo = _FakePartnerRequestsRepo();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPartnerRequestsRepositoryProvider.overrideWithValue(fakeRepo),
          ],
          child: const MaterialApp(
            locale: Locale('ar'),
            supportedLocales: [Locale('ar'), Locale('en')],
            localizationsDelegates: [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: PartnerRequestsScreen(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify request info & direct action buttons are visible
      expect(find.text('Nile Grill'), findsOneWidget);
      expect(find.byKey(const ValueKey('partner_chat_btn_pr-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('partner_copy_btn_pr-1')), findsOneWidget);

      // Tap Copy Number
      await tester.tap(find.byKey(const ValueKey('partner_copy_btn_pr-1')));
      await tester.pump();
      expect(copiedText, '+201097345351');

      // Open details sheet and Approve
      await tester.tap(find.text('Nile Grill'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('sheet_start_chat_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('sheet_copy_phone_btn')), findsOneWidget);

      final approveBtn = find.byKey(const ValueKey('sheet_approve_btn'));
      final sheetScrollable = find
          .descendant(
            of: find.byType(DraggableScrollableSheet),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        approveBtn,
        150,
        scrollable: sheetScrollable,
      );
      await tester.ensureVisible(approveBtn);
      await tester.pumpAndSettle();
      await tester.tap(approveBtn);
      await tester.pumpAndSettle();

      expect(fakeRepo.lastUpdatedStatus, PartnerRequestStatus.APPROVED);
      expect(tester.takeException(), isNull);
    },
  );
}
