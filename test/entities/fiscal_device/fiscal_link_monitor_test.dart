import 'package:flutter_test/flutter_test.dart';
import 'package:retail_pos/entities/fiscal_device/index.dart';

const _here = '192.0.2.56:9100';
const _other = '192.0.2.57:9100';

FiscalDeviceException _refusal(FiscalErrorKind kind) =>
    FiscalDeviceException(kind);

void main() {
  late DateTime now;
  late FiscalLinkMonitor monitor;
  late int notified;

  setUp(() {
    now = DateTime(2026, 12, 3, 14, 32);
    monitor = FiscalLinkMonitor(clock: () => now);
    notified = 0;
    monitor.addListener(() => notified++);
  });

  tearDown(() => monitor.dispose());

  test('без нито една команда за апарата не се знае нищо', () {
    expect(monitor.linkOf(_here), isNull);
  });

  test('отговорът записва часа и е пресен 15 минути', () {
    monitor.recordAnswer(_here, 'readStatus');

    final link = monitor.linkOf(_here)!;
    expect(link.lastContact, now);
    expect(link.failure, isNull);
    expect(link.issue, isNull);
    expect(link.isFresh(now.add(const Duration(minutes: 14))), isTrue);
    expect(link.isFresh(now.add(FiscalLink.freshFor)), isFalse);
    expect(notified, 1);
  });

  test('отказ по връзката пази последния отговор и не е контакт', () {
    monitor.recordAnswer(_here, 'readStatus');
    final answered = now;
    now = now.add(const Duration(minutes: 3));

    monitor.recordRefusal(
      _here,
      'printSale',
      _refusal(FiscalErrorKind.unreachable),
    );

    final link = monitor.linkOf(_here)!;
    expect(link.failure, FiscalErrorKind.unreachable);
    expect(link.lastContact, answered);
  });

  test('следващият отговор сваля отказа по връзката', () {
    monitor.recordRefusal(_here, 'readStatus', _refusal(FiscalErrorKind.busy));
    monitor.recordAnswer(_here, 'readStatus');

    expect(monitor.linkOf(_here)!.failure, isNull);
  });

  test('отказ на апарата е отговор: връзката е потвърдена, '
      'а отказът стои отделно', () {
    final paper = _refusal(FiscalErrorKind.paperOut);
    monitor.recordRefusal(_here, 'printSale', paper);

    final link = monitor.linkOf(_here)!;
    expect(link.lastContact, now);
    expect(link.failure, isNull);
    expect(link.issue, same(paper));
  });

  test('отказът не изтича с времето и не пада от друга команда', () {
    monitor.recordRefusal(
      _here,
      'printZReport',
      _refusal(FiscalErrorKind.zReportRequired),
    );
    now = now.add(const Duration(hours: 3));
    monitor.recordAnswer(_here, 'readStatus');

    final link = monitor.linkOf(_here)!;
    expect(link.issue?.kind, FiscalErrorKind.zReportRequired);
    expect(link.isFresh(now), isTrue);
  });

  test('отказът пада, когато същата команда мине', () {
    monitor.recordRefusal(
      _here,
      'printZReport',
      _refusal(FiscalErrorKind.zReportRequired),
    );
    monitor.recordAnswer(_here, 'printZReport');

    expect(monitor.linkOf(_here)!.issue, isNull);
  });

  test('отпечатан бон сваля всеки отказ, и паролата', () {
    monitor.recordRefusal(
      _here,
      'writeOperatorName',
      _refusal(FiscalErrorKind.invalidPassword),
    );
    monitor.recordAnswer(_here, 'printSale');

    expect(monitor.linkOf(_here)!.issue, isNull);
  });

  test('минала проверка преди продажба сваля състоянието на апарата, '
      'но не и грешната парола', () {
    monitor.recordRefusal(
      _here,
      'printSale',
      _refusal(FiscalErrorKind.paperOut),
    );
    monitor.recordAnswer(_here, 'ensureReadyForSale');
    expect(monitor.linkOf(_here)!.issue, isNull);

    monitor.recordRefusal(
      _here,
      'printSale',
      _refusal(FiscalErrorKind.invalidPassword),
    );
    monitor.recordAnswer(_here, 'ensureReadyForSale');
    expect(monitor.linkOf(_here)!.issue?.kind, FiscalErrorKind.invalidPassword);
  });

  test('отказ за една операция потвърждава връзката, без да е отказ на '
      'апарата', () {
    monitor.recordRefusal(
      _here,
      'printStorno',
      _refusal(FiscalErrorKind.notEnoughCash),
    );

    final link = monitor.linkOf(_here)!;
    expect(link.lastContact, now);
    expect(link.issue, isNull);
  });

  test('друг адрес започва начисто', () {
    monitor.recordRefusal(
      _here,
      'printSale',
      _refusal(FiscalErrorKind.paperOut),
    );
    monitor.recordAnswer(_other, 'readStatus');

    expect(monitor.linkOf(_here), isNull);
    expect(monitor.linkOf(_other)!.issue, isNull);
  });

  test('след dispose запис не гърми', () {
    final disposed = FiscalLinkMonitor(clock: () => now)..dispose();
    expect(() => disposed.recordAnswer(_here, 'readStatus'), returnsNormally);
  });
}
