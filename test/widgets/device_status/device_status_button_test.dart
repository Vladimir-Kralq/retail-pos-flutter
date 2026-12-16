import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:retail_pos/app/theme/index.dart';
import 'package:retail_pos/entities/fiscal_device/index.dart';
import 'package:retail_pos/features/device_settings/index.dart';
import 'package:retail_pos/shared/config/index.dart';
import 'package:retail_pos/shared/l10n/index.dart';
import 'package:retail_pos/shared/services/index.dart';
import 'package:retail_pos/shared/ui/theme/index.dart';
import 'package:retail_pos/widgets/device_status/index.dart';
import 'package:provider/provider.dart';

import '../../support/layout_check.dart';
import '../../support/profile_shift.dart';

const _endpoint = '192.0.2.56:9100';

/// Проверката на сървъра без сървър: отговаря каквото е казано.
class _Ping implements ServerPingService {
  bool connected = true;
  int checks = 0;

  @override
  Future<bool> checkConnection() async {
    checks++;
    return connected;
  }

  @override
  void dispose() {}
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final tempDir = await Directory.systemTemp.createTemp('pos_device_status');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => tempDir.path,
        );
    await GetStorage.init(SettingsStorageService.container);
    await SettingsStorageService.init();
    await loadPosFonts();
  });

  final contact = DateTime(2026, 12, 3, 14, 32);
  late DateTime now;
  late _Ping ping;
  late ShiftContext shift;
  late FiscalLinkMonitor monitor;
  late DeviceSettingsProvider settings;
  late int tapsBehind;

  setUp(() async {
    await GetStorage(SettingsStorageService.container).erase();
    now = contact;
    ping = _Ping();
    shift = profileShift();
    monitor = FiscalLinkMonitor(clock: () => now);
    settings = DeviceSettingsProvider(shift: shift, fiscalLink: monitor);
    tapsBehind = 0;
  });

  tearDown(() {
    settings.dispose();
    monitor.dispose();
  });

  void withFiscal() =>
      shift.setFiscalDevice(host: '192.0.2.56', port: 9100, till: 1);

  Widget host({ThemeData? theme, Locale locale = const Locale('bg')}) =>
      ChangeNotifierProvider.value(
        value: settings,
        child: MaterialApp(
          theme: theme ?? AppTheme.light,
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Stack(
              children: [
                // Продажбата отдолу: докосване извън панела не бива да я
                // стига.
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => tapsBehind++,
                  ),
                ),
                // Където е в хедъра: вдясно, преди „Обнови“ и човека.
                Positioned(
                  top: PosDimens.gapMd,
                  right: PosDimens.gapXxl * 4,
                  child: DeviceStatusButton(ping: ping, clock: () => now),
                ),
              ],
            ),
          ),
        ),
      );

  Finder panel() => find.byType(DeviceStatusPanel);
  Finder inPanel(String text) =>
      find.descendant(of: panel(), matching: find.text(text));

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.byType(DeviceStatusButton));
    await tester.pumpAndSettle();
  }

  group('иконата', () {
    testWidgets('същата като досега: зелена „Има връзка“, червена „Няма '
        'връзка“', (tester) async {
      await tester.pumpWidget(host());
      await tester.pump();
      expect(find.byIcon(Icons.wifi), findsOneWidget);
      expect(find.byTooltip('Има връзка'), findsOneWidget);
      final icon = tester.widget<Icon>(find.byIcon(Icons.wifi));
      expect(icon.size, 20);
      expect(
        tester.getSize(find.byType(DeviceStatusButton)),
        const Size.square(PosDimens.touch),
      );

      ping.connected = false;
      await tester.pump(const Duration(seconds: 15));
      expect(find.byIcon(Icons.wifi_off), findsOneWidget);
      expect(find.byTooltip('Няма връзка'), findsOneWidget);
    });

    testWidgets('проверява сървъра на 15 s, както досега', (tester) async {
      await tester.pumpWidget(host());
      await tester.pump();
      expect(ping.checks, 1);

      await tester.pump(const Duration(seconds: 45));
      expect(ping.checks, 4);
    });

    testWidgets('точка до иконата само при видян отказ на ФУ', (tester) async {
      withFiscal();
      await tester.pumpWidget(host());
      final dot = find.byKey(const Key('device-status-problem'));
      expect(dot, findsNothing);

      // Отговорът, дори остарял, не е проблем.
      monitor.recordAnswer(_endpoint, 'readStatus');
      now = contact.add(const Duration(hours: 1));
      await tester.pump();
      expect(dot, findsNothing);

      monitor.recordRefusal(
        _endpoint,
        'printSale',
        const FiscalDeviceException(FiscalErrorKind.paperOut),
      );
      await tester.pump();
      expect(dot, findsOneWidget);
      // Цветът и думата на иконата остават за сървъра.
      expect(find.byTooltip('Има връзка'), findsOneWidget);
    });
  });

  group('панелът', () {
    testWidgets('без ФУ на профила — само сървърът', (tester) async {
      await tester.pumpWidget(host());
      await open(tester);

      expect(inPanel('Състояние на устройствата'), findsOneWidget);
      expect(inPanel(ProductBranding.serverName), findsOneWidget);
      expect(inPanel('Има връзка'), findsOneWidget);
      expect(inPanel('Фискално устройство'), findsNothing);
    });

    testWidgets('с ФУ на профила — и то, още непроверено', (tester) async {
      withFiscal();
      await tester.pumpWidget(host());
      await open(tester);

      expect(inPanel('Фискално устройство'), findsOneWidget);
      expect(inPanel('Още не е проверено'), findsOneWidget);
    });

    testWidgets('само показва: нито бутон, нито поле', (tester) async {
      withFiscal();
      monitor.recordRefusal(
        _endpoint,
        'printZReport',
        const FiscalDeviceException(FiscalErrorKind.zReportRequired),
      );
      await tester.pumpWidget(host());
      await open(tester);

      final interactive = find.descendant(
        of: panel(),
        matching: find.byWidgetPredicate(
          (w) =>
              w is ButtonStyleButton ||
              w is IconButton ||
              w is InkResponse ||
              w is GestureDetector ||
              w is EditableText ||
              w is Checkbox ||
              w is Switch,
        ),
      );
      expect(interactive, findsNothing);
    });

    testWidgets('стои под иконата, подравнен с десния ѝ ръб', (tester) async {
      await tester.pumpWidget(host());
      await open(tester);

      final icon = tester.getRect(find.byType(DeviceStatusButton));
      final card = tester.getRect(
        find.descendant(of: panel(), matching: find.byType(Material)).first,
      );
      expect(card.right, moreOrLessEquals(icon.right));
      expect(
        card.top,
        moreOrLessEquals(icon.bottom + DeviceStatusPanel.gapBelowAnchor),
      );
      expect(card.width, DeviceStatusPanel.width);
    });

    testWidgets('затваря се с докосване извън него, без да стигне '
        'продажбата', (tester) async {
      await tester.pumpWidget(host());
      await open(tester);

      await tester.tapAt(const Offset(200, 400));
      await tester.pumpAndSettle();

      expect(panel(), findsNothing);
      expect(tapsBehind, 0);
    });

    testWidgets('затваря се с Esc', (tester) async {
      await tester.pumpWidget(host());
      await open(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(panel(), findsNothing);
    });

    testWidgets('сървърът без връзка е „Няма връзка“', (tester) async {
      ping.connected = false;
      await tester.pumpWidget(host());
      await tester.pump();
      await open(tester);

      expect(inPanel('Няма връзка'), findsOneWidget);
    });
  });

  group('ФУ в панела', () {
    testWidgets('отговор: „Има връзка“ 15 минути, после сиво „Последна '
        'връзка в 14:32“ — и докато панелът е отворен', (tester) async {
      withFiscal();
      monitor.recordAnswer(_endpoint, 'printSale');
      await tester.pumpWidget(host());
      await open(tester);

      expect(inPanel('Има връзка'), findsNWidgets(2));

      now = contact.add(FiscalLink.freshFor);
      await tester.pump(FiscalLink.freshFor);

      expect(inPanel('Последна връзка в 14:32'), findsOneWidget);
      expect(inPanel('Има връзка'), findsOneWidget);
    });

    testWidgets('недостъпен апарат: „Няма връзка“', (tester) async {
      withFiscal();
      monitor.recordRefusal(
        _endpoint,
        'printSale',
        const FiscalDeviceException(FiscalErrorKind.unreachable),
      );
      await tester.pumpWidget(host());
      await open(tester);

      expect(inPanel('Няма връзка'), findsOneWidget);
    });

    testWidgets('зает с друга каса докато касата го чака', (tester) async {
      withFiscal();
      monitor.recordAnswer(_endpoint, 'readStatus');
      await tester.pumpWidget(host());
      await open(tester);

      TcpDatecsTransport.waiting.value++;
      addTearDown(() => TcpDatecsTransport.waiting.value--);
      await tester.pump();

      expect(inPanel('Заето от друга каса'), findsOneWidget);
    });

    testWidgets('отказ на апарата: връзката отделно от отказа', (tester) async {
      withFiscal();
      monitor.recordRefusal(
        _endpoint,
        'printSale',
        const FiscalDeviceException(FiscalErrorKind.zReportRequired),
      );
      await tester.pumpWidget(host());
      await open(tester);

      expect(inPanel('Нужен е Z отчет'), findsOneWidget);
      expect(inPanel('Има връзка'), findsNWidgets(2));

      // Отказът стои и когато отговорът остарее.
      now = contact.add(const Duration(hours: 2));
      await tester.pump(FiscalLink.freshFor);
      expect(inPanel('Последна връзка в 14:32'), findsOneWidget);
      expect(inPanel('Нужен е Z отчет'), findsOneWidget);
    });

    testWidgets('на английски', (tester) async {
      withFiscal();
      monitor.recordRefusal(
        _endpoint,
        'printSale',
        const FiscalDeviceException(FiscalErrorKind.paperOut),
      );
      await tester.pumpWidget(host(locale: const Locale('en')));
      await open(tester);

      expect(inPanel('Device status'), findsOneWidget);
      expect(inPanel('Fiscal device'), findsOneWidget);
      expect(inPanel('Online'), findsNWidgets(2));
      expect(inPanel('Out of paper'), findsOneWidget);
    });
  });

  group('побира се', () {
    for (final size in posWindows) {
      for (final (name, theme) in [
        ('светла', AppTheme.light),
        ('тъмна', AppTheme.dark),
      ]) {
        for (final locale in const [Locale('bg'), Locale('en')]) {
          testWidgets('${windowName(size)}, $name, ${locale.languageCode}', (
            tester,
          ) async {
            setWindow(tester, size);
            withFiscal();
            monitor.recordRefusal(
              _endpoint,
              'readStatus',
              const FiscalDeviceException(FiscalErrorKind.wrongDevice),
            );
            now = contact.add(const Duration(hours: 1));
            await tester.pumpWidget(host(theme: theme, locale: locale));
            await open(tester);

            expect(panel(), findsOneWidget);
            final card = tester.getRect(
              find
                  .descendant(of: panel(), matching: find.byType(Material))
                  .first,
            );
            expect(card.left, greaterThanOrEqualTo(0));
            expect(card.bottom, lessThanOrEqualTo(size.height));
            expectFits(tester);
          });
        }
      }
    }
  });
}
