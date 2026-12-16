import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/entities/fiscal_device/index.dart';
import 'package:retail_pos/widgets/device_status/index.dart';

const _endpoint = '192.0.2.56:9100';

void main() {
  final contact = DateTime(2026, 12, 3, 14, 32);
  late DateTime clock;
  late FiscalLinkMonitor monitor;

  setUp(() {
    clock = contact;
    monitor = FiscalLinkMonitor(clock: () => clock);
  });

  tearDown(() => monitor.dispose());

  FiscalLink? link() => monitor.linkOf(_endpoint);

  DeviceReading fiscal({
    bool checking = false,
    bool waiting = false,
    Duration after = Duration.zero,
  }) => readFiscal(
    link: link(),
    checking: checking,
    waiting: waiting,
    now: contact.add(after),
  );

  group('сървърът', () {
    test('по проверката: има или няма връзка', () {
      expect(readServer(connected: true).condition, DeviceCondition.connected);
      expect(readServer(connected: false).condition, DeviceCondition.offline);
    });
  });

  group('ФУ', () {
    test('без команда в сесията — още не е проверено, без проблем', () {
      expect(fiscal().condition, DeviceCondition.notChecked);
      expect(fiscalProblem(link()), isNull);
    });

    test('отговорът е зелен 15 минути, после сив с часа', () {
      monitor.recordAnswer(_endpoint, 'readStatus');

      final fresh = fiscal(after: const Duration(minutes: 14, seconds: 59));
      expect(fresh.condition, DeviceCondition.connected);
      expect(fresh.freshUntil, contact.add(FiscalLink.freshFor));

      final stale = fiscal(after: FiscalLink.freshFor);
      expect(stale.condition, DeviceCondition.stale);
      expect(stale.lastContact, contact);
      expect(stale.freshUntil, isNull);
      // Остаряло не е проблем: точка до иконата няма.
      expect(fiscalProblem(link()), isNull);
    });

    test('недостъпен апарат е червен и не изтича с времето', () {
      monitor.recordRefusal(
        _endpoint,
        'printSale',
        const FiscalDeviceException(FiscalErrorKind.unreachable),
      );

      expect(
        fiscal(after: const Duration(hours: 5)).condition,
        DeviceCondition.offline,
      );
      expect(fiscalProblem(link()), DeviceProblem.offline);
    });

    test('зает с друга каса и неочакван отговор са оранжеви', () {
      monitor.recordRefusal(
        _endpoint,
        'printSale',
        const FiscalDeviceException(FiscalErrorKind.busy),
      );
      expect(fiscal().condition, DeviceCondition.busy);
      expect(fiscalProblem(link()), DeviceProblem.attention);

      monitor.recordRefusal(
        _endpoint,
        'printSale',
        const FiscalDeviceException(FiscalErrorKind.protocol),
      );
      expect(fiscal().condition, DeviceCondition.unexpectedReply);
      expect(fiscalProblem(link()), DeviceProblem.attention);
    });

    test('отказ на апарата: връзката е потвърдена, готовността — не', () {
      monitor.recordRefusal(
        _endpoint,
        'printZReport',
        const FiscalDeviceException(FiscalErrorKind.zReportRequired),
      );

      final reading = fiscal();
      expect(reading.condition, DeviceCondition.connected);
      expect(reading.issue?.kind, FiscalErrorKind.zReportRequired);
      expect(fiscalProblem(link()), DeviceProblem.attention);

      // Отказът стои и когато отговорът остарее.
      final later = fiscal(after: const Duration(hours: 2));
      expect(later.condition, DeviceCondition.stale);
      expect(later.issue?.kind, FiscalErrorKind.zReportRequired);
    });

    test('проверката и изчакването са оранжеви, но не са видян проблем', () {
      monitor.recordAnswer(_endpoint, 'readStatus');

      expect(fiscal(checking: true).condition, DeviceCondition.checking);
      expect(fiscal(waiting: true).condition, DeviceCondition.busy);
      expect(fiscalProblem(link()), isNull);
    });
  });
}
