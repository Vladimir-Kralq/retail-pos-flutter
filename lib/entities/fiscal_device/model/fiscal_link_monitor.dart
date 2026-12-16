import 'package:flutter/foundation.dart';
import 'package:retail_pos/shared/config/index.dart';
import 'package:retail_pos/shared/services/index.dart';

import 'datecs_error.dart';

/// Какво е видяла касата от апарата при истинските му команди: кога е
/// отговорил за последно и какво е отказал (2026-12-03).
///
/// Само слуша. Връзка към апарата не отваря и команда не праща: апаратът
/// бипка при всяка нова връзка и държи една наведнъж, затова отделна
/// проверка би пречила на другата каса.
@immutable
class FiscalLink {
  /// Колко време отговорът на апарата е пресен. След това касата не знае
  /// дали той още отговаря — което не значи, че не отговаря.
  static const Duration freshFor = Duration(minutes: 15);

  /// Командата не е стигнала до апарата или отговорът му не е по протокола.
  static const Set<FiscalErrorKind> linkKinds = {
    FiscalErrorKind.unreachable,
    FiscalErrorKind.busy,
    FiscalErrorKind.noReply,
    FiscalErrorKind.connectionLost,
    FiscalErrorKind.protocol,
  };

  /// Откази, които са за една операция — сумата на бона, УНП, касовата
  /// наличност, интервалът на фактурите — и не казват нищо за самия апарат.
  /// Апаратът е отговорил; касиерът е видял отказа там, където е станал.
  static const Set<FiscalErrorKind> _operationKinds = {
    FiscalErrorKind.subtotalMismatch,
    FiscalErrorKind.paymentIncomplete,
    FiscalErrorKind.unpUsed,
    FiscalErrorKind.notEnoughCash,
    FiscalErrorKind.cashOperationRefused,
    FiscalErrorKind.otherOperator,
    FiscalErrorKind.invoiceRangeSet,
    FiscalErrorKind.noInvoiceNumber,
  };

  /// Отпечатан фискален документ: апаратът е бил готов за него.
  static const Set<String> _printed = {'printSale', 'printStorno'};

  /// Проверката преди продажба (статус, НАП, `48,?`, часовник). Тя не
  /// пробва паролата на оператора и не чете ИН, а Z отказът е отделна
  /// команда — тези откази минала проверка не сваля.
  static const String _readyForSale = 'ensureReadyForSale';
  static const Set<FiscalErrorKind> _notCheckedBeforeSale = {
    FiscalErrorKind.invalidPassword,
    FiscalErrorKind.wrongDevice,
    FiscalErrorKind.zRefused,
  };

  /// Кога апаратът е отговорил за последно, по часа на сървъра. И отказът
  /// е отговор.
  final DateTime? lastContact;

  /// Защо последната команда не е получила отговор. Null, щом апаратът е
  /// отговорил след това.
  final FiscalErrorKind? failure;

  /// Отказ, който казва нещо за самия апарат: няма хартия, нужен е Z
  /// отчет, грешна парола. Стои, докато по-нова команда не покаже, че е
  /// минал — не изтича с времето.
  final FiscalDeviceException? issue;

  /// Командата, която е получила [issue]: нейният успех го сваля.
  final String? _issueCommand;

  const FiscalLink._({
    this.lastContact,
    this.failure,
    this.issue,
    String? issueCommand,
  }) : _issueCommand = issueCommand;

  static const FiscalLink unknown = FiscalLink._();

  /// Апаратът е отговорил в последните [freshFor].
  bool isFresh(DateTime now) {
    final contact = lastContact;
    return contact != null && now.difference(contact) < freshFor;
  }

  FiscalLink _answered(DateTime now, String command) {
    final issue = this.issue;
    final cleared =
        issue != null &&
        (command == _issueCommand ||
            _printed.contains(command) ||
            (command == _readyForSale &&
                !_notCheckedBeforeSale.contains(issue.kind)));
    return cleared
        ? FiscalLink._(lastContact: now)
        : FiscalLink._(
            lastContact: now,
            issue: issue,
            issueCommand: _issueCommand,
          );
  }

  FiscalLink _refused(DateTime now, String command, FiscalDeviceException e) {
    if (linkKinds.contains(e.kind)) {
      return FiscalLink._(
        lastContact: lastContact,
        failure: e.kind,
        issue: issue,
        issueCommand: _issueCommand,
      );
    }
    if (_operationKinds.contains(e.kind)) {
      return FiscalLink._(
        lastContact: now,
        issue: issue,
        issueCommand: _issueCommand,
      );
    }
    return FiscalLink._(lastContact: now, issue: e, issueCommand: command);
  }
}

/// Пази [FiscalLink] на апарата, с когото касата е говорила за последно.
/// Пишат го командите на [LoggedFiscalDevice]; той не пипа самите команди.
class FiscalLinkMonitor extends ChangeNotifier {
  final DateTime Function() _clock;

  String? _endpoint;
  FiscalLink _link = FiscalLink.unknown;
  bool _disposed = false;

  /// [clock] е стенният час на сървъра ([serverNow]): с него се смята и
  /// колко е минало, и в колко часа е било.
  FiscalLinkMonitor({DateTime Function()? clock}) : _clock = clock ?? serverNow;

  /// Какво е видяно от апарата на [endpoint] („host:port“). Null, ако
  /// касата не е говорила с него в тази сесия.
  FiscalLink? linkOf(String endpoint) => endpoint == _endpoint ? _link : null;

  void recordAnswer(String endpoint, String command) =>
      _record(endpoint, (link, now) => link._answered(now, command));

  void recordRefusal(
    String endpoint,
    String command,
    FiscalDeviceException error,
  ) => _record(endpoint, (link, now) => link._refused(now, command, error));

  void _record(
    String endpoint,
    FiscalLink Function(FiscalLink link, DateTime now) next,
  ) {
    if (_disposed) return;
    final DateTime now;
    try {
      now = _clock();
    } on ServerClockUnknownException catch (error) {
      // Команда към апарата идва след входа, а входът е отговор от сървъра.
      AppLog.warn('fiscal', 'състоянието на ФУ не е записано', error: error);
      return;
    }
    final current = endpoint == _endpoint ? _link : FiscalLink.unknown;
    _endpoint = endpoint;
    _link = next(current, now);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
