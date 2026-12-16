import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:retail_pos/entities/fiscal_device/index.dart';
import 'package:retail_pos/features/device_settings/index.dart';
import 'package:retail_pos/shared/config/index.dart';
import 'package:retail_pos/shared/l10n/index.dart';
import 'package:retail_pos/shared/ui/settings/index.dart';
import 'package:retail_pos/shared/ui/theme/index.dart';
import 'package:provider/provider.dart';

import '../model/device_reading.dart';

/// „Състояние на устройствата“ (2026-12-03): само показва. Бутони,
/// настройки и проверки няма; затваря се с докосване извън него или с Esc.
///
/// Показва сървъра и ФУ на профила, ако има такова. Нищо не пита
/// устройствата: сървърът е по проверката на иконата, ФУ — по истинските
/// му команди ([FiscalLinkMonitor]).
class DeviceStatusPanel extends StatefulWidget {
  /// Колкото да се събере „Последна връзка в 14:32“ до точката.
  static const double width = 320;

  /// От долния ръб на иконата до панела. Иконата е в средата на хедъра
  /// (`headerTall`), а панелът започва под хедъра, не върху ръба му.
  static const double gapBelowAnchor =
      (PosDimens.headerTall - PosDimens.touch) / 2 + PosDimens.gap;

  final ValueListenable<bool> serverConnected;
  final DateTime Function() clock;

  const DeviceStatusPanel({
    super.key,
    required this.serverConnected,
    required this.clock,
  });

  /// Отваря панела под [anchor], подравнен с десния му ръб. Докосването
  /// извън него само го затваря: не стига до продажбата отдолу.
  static Future<void> show(
    BuildContext context, {
    required LayerLink anchor,
    required ValueListenable<bool> serverConnected,
    required DateTime Function() clock,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final instant = MediaQuery.disableAnimationsOf(context);
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: l10n.close,
      barrierColor: Colors.transparent,
      transitionDuration: instant
          ? Duration.zero
          : const Duration(milliseconds: 150),
      pageBuilder: (_, _, _) => Align(
        alignment: Alignment.topLeft,
        child: CompositedTransformFollower(
          link: anchor,
          showWhenUnlinked: false,
          targetAnchor: Alignment.bottomRight,
          followerAnchor: Alignment.topRight,
          offset: const Offset(0, gapBelowAnchor),
          child: DeviceStatusPanel(
            serverConnected: serverConnected,
            clock: clock,
          ),
        ),
      ),
      transitionBuilder: (_, animation, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      ),
    );
  }

  @override
  State<DeviceStatusPanel> createState() => _DeviceStatusPanelState();
}

class _DeviceStatusPanelState extends State<DeviceStatusPanel> {
  /// Събужда панела, когато отговорът на ФУ остарее, докато той е отворен.
  /// Едно събуждане, не проверка: към апарата нищо не тръгва.
  Timer? _staleness;

  @override
  void dispose() {
    _staleness?.cancel();
    super.dispose();
  }

  void _wakeWhenStale(List<DeviceReading> readings, DateTime now) {
    _staleness?.cancel();
    final until = readings.map((r) => r.freshUntil).nonNulls.firstOrNull;
    if (until == null) return;
    _staleness = Timer(until.difference(now), () {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<DeviceSettingsProvider>();
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.serverConnected,
        settings.fiscalLink,
        TcpDatecsTransport.waiting,
      ]),
      builder: (context, _) {
        final now = widget.clock();
        final readings = [
          readServer(connected: widget.serverConnected.value),
          if (settings.isFiscalConfigured)
            readFiscal(
              link: settings.fiscalLinkState,
              checking: settings.isCheckingFiscal,
              waiting: TcpDatecsTransport.waiting.value > 0,
              now: now,
            ),
        ];
        _wakeWhenStale(readings, now);
        return _PanelCard(readings: readings);
      },
    );
  }
}

class _PanelCard extends StatelessWidget {
  final List<DeviceReading> readings;

  const _PanelCard({required this.readings});

  @override
  Widget build(BuildContext context) {
    final pos = context.pos;
    final l10n = AppLocalizations.of(context)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: PosDimens.brMd,
        boxShadow: [
          BoxShadow(
            color: pos.shadow,
            blurRadius: PosDimens.gapLg,
            offset: const Offset(0, PosDimens.gapXs),
          ),
        ],
      ),
      child: Material(
        color: pos.surface,
        shape: RoundedRectangleBorder(
          borderRadius: PosDimens.brMd,
          side: BorderSide(color: pos.border),
        ),
        child: SizedBox(
          width: DeviceStatusPanel.width,
          child: Padding(
            padding: const EdgeInsets.all(PosDimens.gapLg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.deviceStatusTitle,
                  style: context.type.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: PosDimens.gap),
                for (final (i, reading) in readings.indexed) ...[
                  if (i > 0)
                    Divider(
                      height: PosDimens.gapLg,
                      thickness: 1,
                      color: pos.border,
                    ),
                  _DeviceRow(reading),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// „<икона>  Име“, под името състоянието с точка, а под него — отказът на
/// апарата, ако има видян.
class _DeviceRow extends StatelessWidget {
  final DeviceReading reading;

  const _DeviceRow(this.reading);

  @override
  Widget build(BuildContext context) {
    final pos = context.pos;
    final l10n = AppLocalizations.of(context)!;
    final status = _status(context, l10n);
    final issue = reading.issue;

    return Semantics(
      container: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: PosDimens.touch),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(_icon, size: 22, color: pos.textDim),
            const SizedBox(width: PosDimens.gapMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: PosDimens.gapXs,
                children: [
                  Text(_name(l10n), style: context.type.titleSmall),
                  _Line(
                    leading: StatusDot(
                      color: switch (status.status) {
                        final tone? => pos.status(tone).fill,
                        null => pos.textDim,
                      },
                    ),
                    text: status.label,
                  ),
                  if (issue != null)
                    _Line(
                      leading: Icon(
                        Icons.warning_amber_rounded,
                        size: _Line.mark,
                        color: pos.warning,
                      ),
                      text: fiscalIssueLabel(l10n, issue),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData get _icon => switch (reading.kind) {
    DeviceKind.server => Icons.dns_outlined,
    DeviceKind.fiscal => Icons.receipt_long_outlined,
  };

  String _name(AppLocalizations l10n) => switch (reading.kind) {
    DeviceKind.server => ProductBranding.serverName,
    DeviceKind.fiscal => l10n.fiscalDeviceTitle,
  };

  /// Цветът и думата. Null цвят е сивото „не се знае“.
  ({PosStatus? status, String label}) _status(
    BuildContext context,
    AppLocalizations l10n,
  ) => switch (reading.condition) {
    DeviceCondition.connected => (
      status: PosStatus.success,
      label: l10n.online,
    ),
    DeviceCondition.offline => (status: PosStatus.danger, label: l10n.offline),
    DeviceCondition.checking => (
      status: PosStatus.warning,
      label: l10n.deviceStatusChecking,
    ),
    DeviceCondition.busy => (
      status: PosStatus.warning,
      label: l10n.deviceStatusBusy,
    ),
    DeviceCondition.unexpectedReply => (
      status: PosStatus.warning,
      label: l10n.deviceStatusUnexpectedReply,
    ),
    DeviceCondition.stale => (
      status: null,
      label: l10n.deviceStatusLastContact(_time(context, reading.lastContact)),
    ),
    DeviceCondition.notChecked => (
      status: null,
      label: l10n.deviceStatusNotChecked,
    ),
  };

  static String _time(BuildContext context, DateTime? time) => time == null
      ? ''
      : MaterialLocalizations.of(context).formatTimeOfDay(
          TimeOfDay.fromDateTime(time),
          alwaysUse24HourFormat: true,
        );
}

/// Знак и текст на един ред; знакът е в колона колкото иконата на отказа,
/// за да стоят текстовете един под друг.
class _Line extends StatelessWidget {
  static const double mark = 18;

  final Widget leading;
  final String text;

  const _Line({required this.leading, required this.text});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: mark,
        child: Center(child: leading),
      ),
      const SizedBox(width: PosDimens.gap),
      Expanded(
        child: Text(
          text,
          style: context.type.bodySmall?.copyWith(color: context.pos.text),
        ),
      ),
    ],
  );
}

/// Кратко име на отказа на апарата — за реда на ФУ. Каквото няма кратко
/// име, е „Отказа последната операция“; пълният текст касиерът е видял там,
/// където е станал отказът.
String fiscalIssueLabel(AppLocalizations l10n, FiscalDeviceException issue) =>
    switch (issue.kind) {
      FiscalErrorKind.coverOpen => l10n.deviceIssueCoverOpen,
      FiscalErrorKind.paperOut => l10n.deviceIssuePaperOut,
      FiscalErrorKind.printerFault => l10n.deviceIssuePrinterFault,
      FiscalErrorKind.invalidPassword => l10n.deviceIssueInvalidPassword,
      FiscalErrorKind.zReportRequired => l10n.deviceIssueZReportRequired,
      FiscalErrorKind.zRefused => l10n.deviceIssueZRefused,
      FiscalErrorKind.receiptOpen => l10n.deviceIssueReceiptOpen,
      FiscalErrorKind.dateTime ||
      FiscalErrorKind.dateTimeBeforeLastRecord ||
      FiscalErrorKind.dateTimeSuspect ||
      FiscalErrorKind.clockMismatch => l10n.deviceIssueClock,
      FiscalErrorKind.unsentToNap ||
      FiscalErrorKind.deviceBlocked => l10n.deviceIssueBlocked,
      FiscalErrorKind.notFiscal => l10n.deviceIssueNotFiscal,
      FiscalErrorKind.fiscalMemory => l10n.deviceIssueFiscalMemory,
      FiscalErrorKind.electronicJournal => l10n.deviceIssueJournal,
      FiscalErrorKind.wrongDevice => l10n.deviceIssueWrongDevice,
      _ => l10n.deviceIssueRefused,
    };
