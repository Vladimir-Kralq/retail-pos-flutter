import 'package:flutter/foundation.dart';
import 'package:retail_pos/entities/fiscal_device/index.dart';

/// Устройствата, за които касата може надеждно да каже нещо (2026-12-03).
/// Баркод четецът е клавиатура и не казва дали е включен; кантар на кабел и
/// банков терминал касата няма. Затова не са тук.
enum DeviceKind { server, fiscal }

/// Какво знае касата за връзката с устройството.
enum DeviceCondition {
  /// Отговорило е: сървърът — на последната проверка, ФУ — в последните
  /// [FiscalLink.freshFor]. За ФУ това е само връзката, не готовност за
  /// продажба.
  connected,

  /// Последният опит не е стигнал до него.
  offline,

  /// „Провери връзката“ тече.
  checking,

  /// Апаратът е зает с друга каса или не приема връзка на този порт.
  busy,

  /// Отговорът на апарата не е по протокола.
  unexpectedReply,

  /// Отговорило е, но отдавна: касата не знае дали още отговаря.
  stale,

  /// В тази сесия касата още не е говорила с него.
  notChecked,
}

/// Проблем, който касата е видяла сама в отказ, а не предполага.
enum DeviceProblem {
  /// Командата не стигна до апарата.
  offline,

  /// Апаратът отговори, но с отказ, или е зает с друга каса.
  attention,
}

@immutable
class DeviceReading {
  final DeviceKind kind;
  final DeviceCondition condition;

  /// Кога устройството е отговорило за последно, ако касата го знае.
  final DateTime? lastContact;

  /// Отказ на апарата, който стои, докато по-нова команда не го свали.
  final FiscalDeviceException? issue;

  const DeviceReading({
    required this.kind,
    required this.condition,
    this.lastContact,
    this.issue,
  });

  /// Кога [connected] става [DeviceCondition.stale], ако ще става.
  DateTime? get freshUntil => condition == DeviceCondition.connected
      ? lastContact?.add(FiscalLink.freshFor)
      : null;
}

/// Сървърът: по последната проверка на връзката.
DeviceReading readServer({required bool connected}) => DeviceReading(
  kind: DeviceKind.server,
  condition: connected ? DeviceCondition.connected : DeviceCondition.offline,
);

/// ФУ: по истинските команди ([link]), по текущата проверка и по
/// изчакването на апарат, зает с друга каса. Нищо не пита апарата.
DeviceReading readFiscal({
  required FiscalLink? link,
  required bool checking,
  required bool waiting,
  required DateTime now,
}) => DeviceReading(
  kind: DeviceKind.fiscal,
  condition: _fiscalCondition(link, checking, waiting, now),
  lastContact: link?.lastContact,
  issue: link?.issue,
);

DeviceCondition _fiscalCondition(
  FiscalLink? link,
  bool checking,
  bool waiting,
  DateTime now,
) {
  if (checking) return DeviceCondition.checking;
  if (waiting) return DeviceCondition.busy;
  switch (link?.failure) {
    case FiscalErrorKind.busy:
      return DeviceCondition.busy;
    case FiscalErrorKind.protocol:
      return DeviceCondition.unexpectedReply;
    case final FiscalErrorKind _:
      return DeviceCondition.offline;
    case null:
      break;
  }
  if (link?.lastContact == null) return DeviceCondition.notChecked;
  return link!.isFresh(now) ? DeviceCondition.connected : DeviceCondition.stale;
}

/// Потвърденият проблем с ФУ — за знака до иконата на връзката. Идва само
/// от видян отказ: текуща проверка, изчакване и изтекло време не са
/// проблем.
DeviceProblem? fiscalProblem(FiscalLink? link) {
  if (link == null) return null;
  return switch (link.failure) {
    FiscalErrorKind.busy || FiscalErrorKind.protocol => DeviceProblem.attention,
    final FiscalErrorKind _ => DeviceProblem.offline,
    null => link.issue == null ? null : DeviceProblem.attention,
  };
}
