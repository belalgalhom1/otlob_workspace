import 'package:api/api.dart';
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otlob_customer/features/profile/presentation/pages/register_partner_screen.dart';
import 'package:otlob_customer/features/profile/presentation/providers/profile_controller.dart';

class _FakeVerticalsRepo implements SharedVerticalsRepository {
  @override
  Future<List<dynamic>> getActiveVerticals() async => [
        {'id': 'vert-1', 'name': 'Restaurants', 'nameAr': 'مطاعم'},
        {'id': 'vert-2', 'name': 'Pharmacies', 'nameAr': 'صيدليات'},
      ];
}

class _FakePartnerRequestsRepo implements SharedPartnerRequestsRepository {
  CreatePartnerRequestDto? lastSubmitted;
  List<PartnerRequestItemDto> mine = const [];

  @override
  Future<List<PartnerRequestItemDto>> getMyRequests() async => mine;

  @override
  Future<PartnerRequestItemDto> submitRequest(
    CreatePartnerRequestDto dto,
  ) async {
    lastSubmitted = dto;
    final created = PartnerRequestItemDto((b) {
      b.id = 'pr-100';
      b.userId = 'cust-1';
      b.businessName = dto.businessName;
      b.firstName = dto.firstName;
      b.lastName = dto.lastName;
      b.businessType = dto.businessType;
      b.verticalId = dto.verticalId;
      b.branchesCount = dto.branchesCount;
      b.roleInBusiness = dto.roleInBusiness;
      b.hasTradeLicense = dto.hasTradeLicense;
      b.email = dto.email;
      b.mobileNumber = dto.mobileNumber;
      b.storeLandline = dto.storeLandline;
      b.whatsappUpdates = dto.whatsappUpdates ?? false;
      b.notes = dto.notes;
      b.status = PartnerRequestStatus.PENDING;
      b.createdAt = DateTime.utc(2026, 12, 19, 13, 0);
      b.updatedAt = DateTime.utc(2026, 12, 19, 13, 0);
    });
    mine = [created, ...mine];
    return created;
  }

  @override
  Future<PartnerRequestItemDto> getRequestById(String id) =>
      throw UnimplementedError();

  @override
  Future<PaginatedPartnerRequestsResponseDto> listAllRequests({
    PartnerRequestStatus? status,
    int page = 1,
    int limit = 20,
  }) =>
      throw UnimplementedError();

  @override
  Future<PartnerRequestItemDto> updateStatus(
    String id, {
    required PartnerRequestStatus status,
    String? adminNotes,
  }) =>
      throw UnimplementedError();
}

class _StubProfile extends Profile {
  @override
  ProfileState build() => const ProfileState(
        name: 'Ahmed El-Alfy',
        email: 'ahmed@store.com',
        phone: '+201097345351',
        avatar: '',
        isArabic: true,
      );
}

void main() {
  testWidgets(
    'RegisterPartnerScreen renders in RTL Arabic, prefills profile, validates and submits partner request cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fakeRepo = _FakePartnerRequestsRepo();
      final fakeVerticals = _FakeVerticalsRepo();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            profileProvider.overrideWith(_StubProfile.new),
            sharedVerticalsRepositoryProvider.overrideWithValue(fakeVerticals),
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
              child: RegisterPartnerScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify prefill worked
      expect(find.text('Ahmed'), findsOneWidget);
      expect(find.text('El-Alfy'), findsOneWidget);
      expect(find.text('ahmed@store.com'), findsOneWidget);

      // Fill business name
      await tester.enterText(
        find.byKey(const ValueKey('partner_business_name_field')),
        'مطعم النيل',
      );

      // Select vertical from dynamic backend list
      await tester.ensureVisible(
        find.byKey(const ValueKey('partner_business_type_dropdown')),
      );
      await tester.tap(
        find.byKey(const ValueKey('partner_business_type_dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('مطاعم').last);
      await tester.pumpAndSettle();

      // Choose trade license = Yes
      await tester.ensureVisible(
        find.byKey(const ValueKey('partner_license_yes')),
      );
      await tester.tap(find.byKey(const ValueKey('partner_license_yes')));
      await tester.pumpAndSettle();

      // Scroll to submit button and tap
      await tester.ensureVisible(
        find.byKey(const ValueKey('partner_submit_button')),
      );
      await tester.tap(find.byKey(const ValueKey('partner_submit_button')));
      await tester.pumpAndSettle();

      // Verify exact DTO submitted to backend
      expect(fakeRepo.lastSubmitted, isNotNull);
      expect(fakeRepo.lastSubmitted!.businessName, 'مطعم النيل');
      expect(fakeRepo.lastSubmitted!.verticalId, 'vert-1');
      expect(fakeRepo.lastSubmitted!.businessType, 'مطاعم');
      expect(fakeRepo.lastSubmitted!.hasTradeLicense, isTrue);
      expect(fakeRepo.lastSubmitted!.mobileNumber, '+201097345351');
      expect(fakeRepo.lastSubmitted!.roleInBusiness, PartnerBusinessRole.OWNER);

      // Verify UI transitioned to Pending Review status card
      expect(find.text('قيد المراجعة'), findsOneWidget);
      expect(find.text('طلبك قيد المراجعة حالياً'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
