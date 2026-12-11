import 'package:material_ui/material_ui.dart';

import '../state.dart';
import '../theme.dart';

/// Layar alarm. Dibuka otomatis saat suhu melewati batas aman atau E-STOP aktif.
class AlarmScreen extends StatelessWidget {
  const AlarmScreen({super.key, required this.state});
  final ChamberState state;

  static String _two(int v) => v.toString().padLeft(2, '0');
  static String _dec(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final s = state;
        final isEstopAlarm = s.alarmType == 'ESTOP' || s.isEstop;
        final stopped = !s.isRunning && (s.alarmStopped || isEstopAlarm);
        final t = s.alarmAt ?? DateTime.now();
        final time = '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';
        final bg = (!isEstopAlarm && stopped)
            ? AppColors.surfaceVariant
            : AppColors.errorContainer;
        final fg = (!isEstopAlarm && stopped)
            ? AppColors.primary
            : AppColors.onErrorContainer;

        final tempDisplay = s.tempActual == null ? '–' : _dec(s.tempActual!);

        return Scaffold(
          appBar: AppBar(
            backgroundColor: bg,
            foregroundColor: fg,
            title: Text(isEstopAlarm ? 'Emergency Stop' : 'Alarm suhu'),
          ),
          body: Column(
            children: [
              // Ringkasan
              Container(
                width: double.infinity,
                color: bg,
                padding: const EdgeInsets.fromLTRB(
                  Gap.page,
                  Gap.sm,
                  Gap.page,
                  Gap.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isEstopAlarm
                          ? 'Emergency Stop aktif'
                          : (stopped
                                ? 'Unit sudah dimatikan'
                                : 'Suhu melebihi batas aman'),
                      style: AppText.title.copyWith(color: fg),
                    ),
                    const SizedBox(height: Gap.sm),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: tempDisplay),
                          TextSpan(
                            text: ' °C',
                            style: AppText.title.copyWith(color: fg),
                          ),
                        ],
                      ),
                      style: AppText.readout.copyWith(
                        color: (!isEstopAlarm && stopped)
                            ? AppColors.onSurface
                            : AppColors.error,
                        fontSize: 56,
                      ),
                    ),
                    Text(
                      isEstopAlarm
                          ? (s.estopReason ??
                                'Semua relay dimatikan dan PWM VFD diset 0%.')
                          : (stopped
                                ? 'VFD, kipas, dan misting dihentikan. Tunggu suhu turun di bawah ${s.maxTemp.round()}°C sebelum menyalakan lagi.'
                                : 'Batas ${s.maxTemp.round()}°C. Terpicu pukul $time${s.alarmTemp != null ? ' pada ${_dec(s.alarmTemp!)}°C' : ''}.'),
                      style: AppText.body.copyWith(color: fg),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: ListView(
                  children: [
                    _row('Status mesin', s.machineState.label),
                    _row(
                      'Kecepatan VFD',
                      '${s.vfdSpeedPercent.round()}% (PWM ${_dec(s.vfdPwmActiveDuty)}%)',
                    ),
                    _row('Sensor', ChamberState.sensorName),
                    if (isEstopAlarm)
                      _row(
                        'Tombol E-STOP Fisik',
                        s.physicalEstopEngaged
                            ? 'Masih tertekan (Pin 33)'
                            : 'Sudah dilepas',
                      )
                    else
                      _row(
                        'Bunyi alarm',
                        stopped
                            ? 'Mati'
                            : (s.alarmMuted ? 'Disenyapkan' : 'Berbunyi'),
                      ),
                  ],
                ),
              ),

              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Gap.page,
                    Gap.sm,
                    Gap.page,
                    Gap.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (isEstopAlarm) ...[
                        FilledButton.icon(
                          onPressed: s.physicalEstopEngaged
                              ? null
                              : () async {
                                  final err = await s.resetEstop();
                                  if (!context.mounted) return;
                                  if (err == null) {
                                    Navigator.of(context).pop();
                                  } else {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(err),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                },
                          icon: const Icon(Icons.restart_alt_rounded),
                          label: const Text('Reset E-STOP ke IDLE'),
                        ),
                        const SizedBox(height: Gap.sm),
                        OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Kembali ke kontrol'),
                        ),
                      ] else ...[
                        FilledButton.icon(
                          onPressed: stopped
                              ? null
                              : () async {
                                  await s.stopFromAlarm();
                                },
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.error,
                            foregroundColor: AppColors.onError,
                          ),
                          icon: const Icon(Icons.power_settings_new),
                          label: Text(
                            stopped
                                ? 'Unit sudah mati'
                                : 'Matikan unit sekarang',
                          ),
                        ),
                        const SizedBox(height: Gap.sm),
                        if (!stopped)
                          OutlinedButton(
                            onPressed: () async {
                              await s.toggleAlarmMute();
                            },
                            child: Text(
                              s.alarmMuted
                                  ? 'Bunyikan lagi'
                                  : 'Senyapkan alarm',
                            ),
                          )
                        else
                          OutlinedButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: const Text('Kembali ke kontrol'),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _row(String label, String value) => Column(
    children: [
      ListTile(
        title: Text(
          label,
          style: AppText.body.copyWith(color: AppColors.onSurfaceVariant),
        ),
        trailing: Text(
          value,
          style: AppText.body.copyWith(
            color: AppColors.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      const Divider(indent: Gap.page, endIndent: Gap.page),
    ],
  );
}
