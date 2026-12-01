import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vendor/core/providers.dart';
import 'package:vendor/features/vendors/presentation/vendor_members_provider.dart';
import 'package:vendor/features/vendors/presentation/vendor_members_screen.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

class _FakeVendorsRepo extends Fake implements AdminVendorsRepository {
  @override
  Future<dynamic> getBranches(String vendorId) async => const [];
}

class _CapturingVendorMembersNotifier extends VendorMembersNotifier {
  Map<String, dynamic>? lastAdded;
  Map<String, dynamic>? lastUpdated;

  @override
  AsyncValue<List<dynamic>> build(String vendorId) {
    return const AsyncValue.data([
      {
        'id': 'm-1',
        'role': 'MANAGER',
        'branchId': null,
        'user': {
          'id': 'u-1',
          'name': 'محمد علي',
          'email': 'mohamed@alkheir.com',
          'phone': '+201000000001',
          'title': 'Branch Supervisor',
          'titleAr': 'مشرف فرع',
        },
      },
    ]);
  }

  @override
  Future<void> addMember({
    required String email,
    required String phone,
    required String role,
    String? branchId,
    String? title,
    String? titleAr,
  }) async {
    lastAdded = {
      'email': email,
      'phone': phone,
      'role': role,
      'branchId': branchId,
      'title': title,
      'titleAr': titleAr,
    };
  }

  @override
  Future<void> updateRole(
    String memberId,
    String role, {
    String? branchId,
    bool updateBranch = false,
    String? title,
    String? titleAr,
    bool updateTitle = false,
  }) async {
    lastUpdated = {
      'memberId': memberId,
      'role': role,
      'branchId': branchId,
      'updateBranch': updateBranch,
      'title': title,
      'titleAr': titleAr,
      'updateTitle': updateTitle,
    };
  }
}

void main() {
  testWidgets(
    'VendorMembersScreen requires both email & phone and submits job title from Add & Edit dialogs in Arabic RTL at 360px',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late _CapturingVendorMembersNotifier notifier;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminVendorsRepositoryProvider.overrideWithValue(_FakeVendorsRepo()),
            vendorMembersProvider.overrideWith(() {
              notifier = _CapturingVendorMembersNotifier();
              return notifier;
            }),
          ],
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: ThemeData.dark(),
            home: const VendorMembersScreen(
              vendorId: 'v-1',
              vendorName: 'Al kheir',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Existing member's Arabic job title is rendered on the card
      expect(find.text('مشرف فرع'), findsOneWidget);

      // Open Add Team Member dialog
      await tester.tap(find.text('إضافة عضو'));
      await tester.pumpAndSettle();

      // Submitting with only email (missing phone) must fail validation
      await tester.enterText(
        find.byKey(const ValueKey('add_member_email')),
        'cashier@alkheir.com',
      );
      final addButton = find.text('إضافة').last;
      await tester.ensureVisible(addButton);
      await tester.tap(addButton);
      await tester.pumpAndSettle();

      expect(notifier.lastAdded, isNull);
      expect(
        find.text('يرجى إدخال البريد الإلكتروني ورقم الهاتف'),
        findsOneWidget,
      );

      // Fill required phone and English + Arabic job titles
      await tester.enterText(
        find.byKey(const ValueKey('add_member_phone')),
        '01012345678',
      );
      await tester.enterText(
        find.byKey(const ValueKey('add_member_title_en')),
        'Cashier Lead',
      );
      await tester.enterText(
        find.byKey(const ValueKey('add_member_title_ar')),
        'مسؤول كاشير',
      );

      await tester.ensureVisible(addButton);
      await tester.tap(addButton);
      await tester.pumpAndSettle();

      expect(notifier.lastAdded?['email'], 'cashier@alkheir.com');
      expect(notifier.lastAdded?['phone'], '01012345678');
      expect(notifier.lastAdded?['title'], 'Cashier Lead');
      expect(notifier.lastAdded?['titleAr'], 'مسؤول كاشير');

      // Open Edit Team Member dialog and verify prefill + update
      await tester.tap(find.byTooltip('تعديل').first);
      await tester.pumpAndSettle();

      expect(find.text('Branch Supervisor'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('edit_member_title_ar')),
        'مدير فرع أول',
      );

      final updateButton = find.text('تحديث').last;
      await tester.ensureVisible(updateButton);
      await tester.tap(updateButton);
      await tester.pumpAndSettle();

      expect(notifier.lastUpdated?['updateTitle'], isTrue);
      expect(notifier.lastUpdated?['title'], 'Branch Supervisor');
      expect(notifier.lastUpdated?['titleAr'], 'مدير فرع أول');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'VendorMembersScreen hides Add/Edit/Delete for STAFF and hides OWNER management for MANAGER while showing Pending Activation badge',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final multiMembers = [
        {
          'id': 'm-owner',
          'role': 'OWNER',
          'branchId': null,
          'user': {
            'id': 'u-owner',
            'name': 'صاحب المتجر',
            'email': 'owner@alkheir.com',
            'phone': '+201000000001',
            'isEmailVerified': true,
          },
        },
        {
          'id': 'm-staff',
          'role': 'STAFF',
          'branchId': null,
          'user': {
            'id': 'u-staff',
            'name': 'موظف جديد',
            'email': 'new.staff@alkheir.com',
            'phone': '+201000000002',
            'isEmailVerified': false,
          },
        },
      ];

      // 1. STAFF sees read-only list: no Add Member, no Edit, no Delete
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminVendorsRepositoryProvider.overrideWithValue(_FakeVendorsRepo()),
            vendorMembersProvider.overrideWith(() => _StaticMembersNotifier(multiMembers)),
          ],
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const VendorMembersScreen(
              vendorId: 'v-1',
              vendorName: 'Al kheir',
              userRole: 'VENDOR_MEMBER',
              vendorRole: 'STAFF',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('إضافة عضو'), findsNothing);
      expect(find.byTooltip('تعديل'), findsNothing);
      expect(find.byTooltip('حذف'), findsNothing);
      expect(find.text('بانتظار التفعيل'), findsOneWidget);

      // 2. MANAGER sees Add Member and can edit/delete STAFF, but NOT OWNER
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminVendorsRepositoryProvider.overrideWithValue(_FakeVendorsRepo()),
            vendorMembersProvider.overrideWith(() => _StaticMembersNotifier(multiMembers)),
          ],
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const VendorMembersScreen(
              vendorId: 'v-1',
              vendorName: 'Al kheir',
              userRole: 'VENDOR_MEMBER',
              vendorRole: 'MANAGER',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('إضافة عضو'), findsOneWidget);
      // Only 1 edit button and 1 delete button (for STAFF, not OWNER)
      expect(find.byTooltip('تعديل'), findsOneWidget);
      expect(find.byTooltip('حذف'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _StaticMembersNotifier extends VendorMembersNotifier {
  final List<dynamic> _members;
  _StaticMembersNotifier(this._members);

  @override
  AsyncValue<List<dynamic>> build(String vendorId) => AsyncValue.data(_members);
}
