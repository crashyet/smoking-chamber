import 'package:material_ui/material_ui.dart';

import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Layar Kontrol utama: suhu MAX31855, kontrol sesi (START/STOP/E-STOP),
/// kecepatan VFD PWM Pin 7, timer misting asap cair, dan status 4 relay.
class ControlScreen extends StatelessWidget {
  const ControlScreen({super.key, required this.state});
  final ChamberState state;

  static const _speedPresets = [0, 25, 50, 75, 100];

  Future<void> _exec(
    BuildContext context,
    Future<String?> Function() action, {
    String? okMessage,
  }) async {
    final err = await action();
    if (!context.mounted) return;
    if (err != null || okMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err ?? okMessage!),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  static String _dec(double v, [int digits = 1]) =>
      v.toStringAsFixed(digits).replaceAll('.', ',');

  static String _mmss(double totalSeconds) {
    final sec = totalSeconds.round().clamp(0, 359999);
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final s = state;
    final m = s.misting;
    final tempText = s.tempActual == null ? '–' : _dec(s.tempActual!, 1);
    final tempNote = s.hasSensorFault
        ? 'Fault: ${s.sensorFault}'
        : s.internalTemp != null
        ? 'Chip ${_dec(s.internalTemp!, 1)}°C • batas ${s.maxTemp.round()}°C'
        : 'Batas aman ${s.maxTemp.round()}°C';

    return RefreshIndicator(
      onRefresh: s.poll,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.lg),
        children: [
          // Banner E-STOP aktif
          if (s.isEstop) ...[
            Card(
              color: AppColors.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(Gap.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.emergency_rounded,
                          color: AppColors.error,
                        ),
                        const SizedBox(width: Gap.sm),
                        Expanded(
                          child: Text(
                            'EMERGENCY STOP AKTIF',
                            style: AppText.subtitle.copyWith(
                              color: AppColors.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Gap.xs),
                    Text(
                      s.estopReason ??
                          'Semua relay diputus dan PWM VFD diset 0%.',
                      style: AppText.small.copyWith(
                        color: AppColors.onErrorContainer,
                      ),
                    ),
                    if (s.physicalEstopEngaged) ...[
                      const SizedBox(height: Gap.xs),
                      Text(
                        'Lepas tombol fisik E-STOP (Pin 33) terlebih dahulu sebelum reset.',
                        style: AppText.small.copyWith(
                          color: AppColors.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: Gap.md),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: s.physicalEstopEngaged
                            ? null
                            : () => _exec(
                                context,
                                s.resetEstop,
                                okMessage:
                                    'E-STOP di-reset, sistem kembali IDLE',
                              ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.onPrimary,
                        ),
                        icon: const Icon(Icons.restart_alt_rounded),
                        label: const Text('Reset E-STOP ke IDLE'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: Gap.md),
          ],

          // Banner peringatan sensor MAX31855
          if (s.hasSensorFault) ...[
            Card(
              color: AppColors.surfaceLow,
              child: ListTile(
                leading: const Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.secondary,
                ),
                title: Text('Sensor MAX31855: ${s.sensorFault}'),
                subtitle: const Text(
                  'Periksa probe termokopel Type-K. Timer misting tetap dapat berjalan normal.',
                ),
              ),
            ),
            const SizedBox(height: Gap.md),
          ],

          // Pembacaan aktual (Suhu + VFD) & tombol START / STOP / E-STOP
          Card(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Gap.md,
                    Gap.md,
                    Gap.md,
                    Gap.sm,
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      children: [
                        Expanded(
                          child: _Readout(
                            label: 'Suhu chamber',
                            value: tempText,
                            unit: '°C',
                            note: tempNote,
                            color: s.overheat || s.hasSensorFault
                                ? AppColors.error
                                : AppColors.onSurface,
                          ),
                        ),
                        const VerticalDivider(width: Gap.lg),
                        Expanded(
                          child: _Readout(
                            label: 'Kecepatan VFD',
                            value: s.vfdSpeedPercent.round().toString(),
                            unit: '%',
                            note: s.isRunning
                                ? 'PWM aktif ${_dec(s.vfdPwmActiveDuty, 1)}%'
                                : 'Maks PWM ${_dec(s.vfdMaxPwmDutyActive, 0)}%',
                            color: AppColors.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.all(Gap.md),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: s.isIdle
                                  ? () => _exec(
                                      context,
                                      s.startSession,
                                      okMessage: 'Sesi pengasapan dimulai',
                                    )
                                  : null,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.success,
                                foregroundColor: AppColors.onPrimary,
                              ),
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text('START'),
                            ),
                          ),
                          const SizedBox(width: Gap.sm),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: s.isRunning
                                  ? () => _exec(
                                      context,
                                      s.stopSession,
                                      okMessage: 'Sesi dihentikan (IDLE)',
                                    )
                                  : null,
                              icon: const Icon(Icons.stop_rounded),
                              label: const Text('STOP'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Gap.sm),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => _exec(
                            context,
                            s.triggerEstop,
                            okMessage: 'E-STOP darurat diaktifkan!',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.error,
                            foregroundColor: AppColors.onError,
                          ),
                          icon: const Icon(Icons.power_settings_new_rounded),
                          label: const Text('E-STOP DARURAT'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Kecepatan VFD (Pin 7 PWM -> 0-10V)
          const SectionLabel('Kecepatan Motor VFD (PWM Pin 7)'),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                Gap.md,
                Gap.sm,
                Gap.sm,
                Gap.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Skala kecepatan',
                              style: AppText.body.copyWith(
                                color: AppColors.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              'Target PWM fisik: ${_dec(s.activePwmPreview, 2)}% (batas ${_dec(s.vfdMaxPwmDutyActive, 0)}%)',
                              style: AppText.small.copyWith(
                                color: AppColors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ValueStepper(
                        value: '${s.vfdSpeedPercent.round()}%',
                        what: 'kecepatan VFD',
                        onMinus: s.isEstop
                            ? () {}
                            : () => s.setVfdSpeed(
                                s.vfdSpeedPercent - s.speedStep,
                                immediate: true,
                              ),
                        onPlus: s.isEstop
                            ? () {}
                            : () => s.setVfdSpeed(
                                s.vfdSpeedPercent + s.speedStep,
                                immediate: true,
                              ),
                        minWidth: 68,
                        style: AppText.value.copyWith(
                          color: AppColors.onSurface,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: s.vfdSpeedPercent.clamp(0.0, 100.0),
                    min: 0,
                    max: 100,
                    divisions: 100,
                    onChanged: s.isEstop
                        ? null
                        : (v) => s.setVfdSpeed(v.roundToDouble()),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: Gap.sm),
                    child: Wrap(
                      spacing: Gap.sm,
                      runSpacing: Gap.sm,
                      children: [
                        for (final pct in _speedPresets)
                          ChoiceChip(
                            label: Text('$pct%'),
                            selected: s.vfdSpeedPercent.round() == pct,
                            showCheckmark: false,
                            onSelected: s.isEstop
                                ? null
                                : (_) => s.setVfdSpeed(
                                    pct.toDouble(),
                                    immediate: true,
                                  ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Misting Asap Cair (Berbasis Timer)
          SectionLabel(
            'Misting Asap Cair (Timer)',
            trailing: TextButton.icon(
              onPressed: m.active
                  ? null
                  : () => _exec(
                      context,
                      s.resetMistingTimer,
                      okMessage: 'Timer misting di-reset dari 00:00',
                    ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Reset Timer'),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(Gap.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _mistingHeadline(s),
                          style: AppText.subtitle.copyWith(
                            color: m.active
                                ? AppColors.secondary
                                : AppColors.onSurface,
                          ),
                        ),
                      ),
                      _StatusPill(
                        label: m.active
                            ? m.stage
                            : (m.triggerExecuted
                                  ? 'SELESAI'
                                  : (s.isRunning ? 'MENUNGGU' : 'SIAGA')),
                        active: m.active || (s.isRunning && !m.triggerExecuted),
                        highlightColor: m.active
                            ? AppColors.secondary
                            : AppColors.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.sm),
                  if (m.active && m.sprayDurationConfigSec > 0) ...[
                    LinearProgressIndicator(
                      value:
                          (1.0 -
                                  (m.remainingSeconds /
                                      m.sprayDurationConfigSec))
                              .clamp(0.0, 1.0),
                      color: AppColors.secondary,
                      backgroundColor: AppColors.surfaceHigh,
                    ),
                    const SizedBox(height: Gap.sm),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: _MiniMetric(
                          label: 'Durasi sesi',
                          value: _mmss(m.sessionElapsedSec),
                        ),
                      ),
                      Expanded(
                        child: _MiniMetric(
                          label: m.active ? 'Sisa semprot' : 'Hitung mundur',
                          value: m.active
                              ? '${_dec(m.remainingSeconds, 1)} dtk'
                              : (s.isRunning && !m.triggerExecuted
                                    ? _mmss(m.countdownToSpraySec)
                                    : '–'),
                        ),
                      ),
                      Expanded(
                        child: _MiniMetric(
                          label: 'Jadwal',
                          value:
                              '${_dec(m.triggerDelayMin, 0)}m / ${_dec(m.sprayDurationConfigSec, 1)}s',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // Status 4 Relay & Aktuator
          const SectionLabel('Status Relay & Aktuator'),
          Card(
            child: Column(
              children: [
                _RelayRow(
                  name: 'Relay 1 • Solenoid Asap Cair',
                  pin: 'Pin 13 (Active LOW)',
                  isOn: s.outputs.solenoidValve,
                ),
                const Divider(indent: Gap.page),
                _RelayRow(
                  name: 'Relay 2 • VFD Run / Stop',
                  pin: 'Pin 15 (Active LOW)',
                  isOn: s.outputs.vfdRelay,
                ),
                const Divider(indent: Gap.page),
                _RelayRow(
                  name: 'Relay 3 • Kipas Sirkulasi AC',
                  pin: 'Pin 16 (Active LOW)',
                  isOn: s.outputs.fansRelay,
                ),
                const Divider(indent: Gap.page),
                _RelayRow(
                  name: 'Relay 4 • Pompa Air Sanyo',
                  pin: 'Pin 11 (Active LOW)',
                  isOn: s.outputs.waterPump,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _mistingHeadline(ChamberState s) {
    final m = s.misting;
    if (m.active) {
      return 'Menyemprot asap cair (${m.stage})';
    }
    if (m.triggerExecuted) {
      return 'Penyemprotan sesi ini sudah selesai';
    }
    if (s.isRunning) {
      return 'Menunggu jadwal semprot menit ke-${_dec(m.triggerDelayMin, 1)}';
    }
    return 'Siap berjalan saat sesi dimulai';
  }
}

class _Readout extends StatelessWidget {
  const _Readout({
    required this.label,
    required this.value,
    required this.unit,
    required this.note,
    required this.color,
  });
  final String label, value, unit, note;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: AppText.small.copyWith(color: AppColors.onSurfaceVariant),
      ),
      const SizedBox(height: 2),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: value),
              TextSpan(
                text: ' $unit',
                style: AppText.subtitle.copyWith(
                  color: AppColors.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          style: AppText.readout.copyWith(color: color),
        ),
      ),
      Text(
        note,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppText.small.copyWith(color: AppColors.onSurfaceVariant),
      ),
    ],
  );
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({required this.label, required this.value});
  final String label, value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: AppText.small.copyWith(color: AppColors.onSurfaceVariant),
      ),
      const SizedBox(height: 2),
      Text(value, style: AppText.valueSm.copyWith(color: AppColors.onSurface)),
    ],
  );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.label,
    required this.active,
    this.highlightColor = AppColors.success,
  });
  final String label;
  final bool active;
  final Color highlightColor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: active
          ? highlightColor.withValues(alpha: 0.14)
          : AppColors.surfaceContainer,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      label,
      style: AppText.time.copyWith(
        color: active ? highlightColor : AppColors.onSurfaceVariant,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _RelayRow extends StatelessWidget {
  const _RelayRow({required this.name, required this.pin, required this.isOn});
  final String name, pin;
  final bool isOn;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    title: Text(name),
    subtitle: Text(pin),
    trailing: _StatusPill(
      label: isOn ? 'ON' : 'OFF',
      active: isOn,
      highlightColor: AppColors.success,
    ),
  );
}
