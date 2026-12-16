import 'dart:async';

import 'package:flutter/material.dart';
import 'package:retail_pos/features/device_settings/index.dart';
import 'package:retail_pos/shared/config/index.dart';
import 'package:retail_pos/shared/l10n/index.dart';
import 'package:retail_pos/shared/services/index.dart';
import 'package:retail_pos/shared/ui/theme/index.dart';
import 'package:provider/provider.dart';

import '../model/device_reading.dart';
import 'device_status_panel.dart';

/// Има ли сървър насреща — и вход към „Състояние на устройствата“.
///
/// Иконата казва само за сървъра: продажба без връзка се проваля видимо на
/// самата продажба, а иконата казва защо, преди касиерът да е започнал да
/// набира. Докосната, тя отваря панела, който само показва (2026-12-03).
/// Видян отказ на ФУ слага малка точка до нея.
///
/// До първата проверка е зелена, не сива (2026-11-09): хедърът се вижда
/// чак след вход, а входът е отговор от сървъра.
class DeviceStatusButton extends StatefulWidget {
  /// Проверката на сървъра; подменя се в тестовете.
  final ServerPingService? ping;

  /// Стенният час на сървъра; подменя се в тестовете.
  final DateTime Function()? clock;

  const DeviceStatusButton({super.key, this.ping, this.clock});

  @override
  State<DeviceStatusButton> createState() => _DeviceStatusButtonState();
}

class _DeviceStatusButtonState extends State<DeviceStatusButton> {
  static const _interval = Duration(seconds: 15);

  late final ServerPingService _ping = widget.ping ?? ServerPingService();
  final ValueNotifier<bool> _connected = ValueNotifier(true);
  final LayerLink _anchor = LayerLink();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _check();
    _timer = Timer.periodic(_interval, (_) => _check());
  }

  Future<void> _check() async {
    final connected = await _ping.checkConnection();
    if (mounted) _connected.value = connected;
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (widget.ping == null) _ping.dispose();
    _connected.dispose();
    super.dispose();
  }

  void _open() => DeviceStatusPanel.show(
    context,
    anchor: _anchor,
    serverConnected: _connected,
    clock: widget.clock ?? serverNow,
  );

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<DeviceSettingsProvider>();
    return CompositedTransformTarget(
      link: _anchor,
      child: ListenableBuilder(
        listenable: Listenable.merge([_connected, settings.fiscalLink]),
        builder: (context, _) => _StatusIcon(
          connected: _connected.value,
          problem: fiscalProblem(settings.fiscalLinkState),
          onTap: _open,
        ),
      ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  final bool connected;
  final DeviceProblem? problem;
  final VoidCallback onTap;

  const _StatusIcon({
    required this.connected,
    required this.problem,
    required this.onTap,
  });

  /// Точката стои на горния десен ъгъл на иконата (20 в средата на 48).
  static const double _dotInset = 11;

  @override
  Widget build(BuildContext context) {
    final pos = context.pos;
    final l10n = AppLocalizations.of(context)!;
    final problem = this.problem;

    return Tooltip(
      message: connected ? l10n.online : l10n.offline,
      child: InkResponse(
        onTap: onTap,
        radius: PosDimens.touch / 2,
        child: SizedBox.square(
          dimension: PosDimens.touch,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                connected ? Icons.wifi : Icons.wifi_off,
                size: 20,
                color: connected ? pos.success : pos.danger,
              ),
              if (problem != null)
                Positioned(
                  top: _dotInset,
                  right: _dotInset,
                  child: _ProblemDot(problem),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Видян проблем с ФУ: червено — командата не стигна до апарата,
/// оранжево — апаратът отказа или е зает. С пръстен в цвета на хедъра, за
/// да се отделя от иконата.
class _ProblemDot extends StatelessWidget {
  final DeviceProblem problem;

  const _ProblemDot(this.problem);

  @override
  Widget build(BuildContext context) {
    final pos = context.pos;
    final color = switch (problem) {
      DeviceProblem.offline => pos.danger,
      DeviceProblem.attention => pos.warning,
    };
    return Container(
      key: const Key('device-status-problem'),
      width: PosDimens.gapMd,
      height: PosDimens.gapMd,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: pos.surface, width: 2),
      ),
    );
  }
}
