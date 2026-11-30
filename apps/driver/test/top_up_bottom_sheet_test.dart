import 'package:driver/core/providers/configuration_provider.dart';
import 'package:driver/features/wallet/presentation/widgets/top_up_bottom_sheet.dart';
import 'package:driver/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

class _FakeConfiguration extends Configuration {
  @override
  AsyncValue<Map<String, dynamic>> build() =>
      const AsyncValue.data({'currency': 'EGP'});
}

Widget _buildSheet({
  required Locale locale,
  required Future<XFile?> Function(ImageSource source) imagePicker,
}) {
  return ProviderScope(
    overrides: [
      configurationProvider.overrideWith(_FakeConfiguration.new),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: ThemeData.dark(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: TopUpBottomSheet(
            platformWallets: const [
              {
                'id': 'pw-1',
                'type': 'INSTAPAY',
                'number': '01018747539',
              },
            ],
            imagePicker: imagePicker,
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'TopUpBottomSheet offers Camera and Gallery options in Arabic RTL at 360px without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final invokedSources = <ImageSource>[];

      await tester.pumpWidget(
        _buildSheet(
          locale: const Locale('ar'),
          imagePicker: (source) async {
            invokedSources.add(source);
            return null;
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('تصوير بالكاميرا'), findsOneWidget);
      expect(find.text('من المعرض'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('top_up_pick_camera')));
      await tester.pumpAndSettle();
      expect(invokedSources, [ImageSource.camera]);

      await tester.tap(find.byKey(const ValueKey('top_up_pick_gallery')));
      await tester.pumpAndSettle();
      expect(invokedSources, [ImageSource.camera, ImageSource.gallery]);

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TopUpBottomSheet renders cleanly in English LTR at 360px without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _buildSheet(
          locale: const Locale('en'),
          imagePicker: (_) async => null,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Take Photo'), findsOneWidget);
      expect(find.text('Gallery'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
