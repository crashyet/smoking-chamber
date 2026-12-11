import 'package:material_ui/material_ui.dart';

import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Layar Pengaturan: koneksi Orange Pi One, misting, motor VFD, proteksi suhu,
/// dan kalibrasi MAX31855. Disimpan persisten ke SQLite Orange Pi One.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.state});
  final ChamberState state;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _urlCtrl;
  final _calCtrl = TextEditingController();
  bool _saving = false;
  bool _connecting = false;
  bool _calibrating = false;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.state.serverUrl);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _calCtrl.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _connectServer() async {
    setState(() => _connecting = true);
    final err = await widget.state.setServerUrl(_urlCtrl.text);
    if (!mounted) return;
    setState(() => _connecting = false);
    _urlCtrl.text = widget.state.serverUrl;
    _toast(
      err == null
          ? 'Terhubung ke ${widget.state.serverUrl}'
          : 'Gagal terhubung: $err',
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final err = await widget.state.saveSettings();
    if (!mounted) return;
    setState(() => _saving = false);
    _toast(
      err == null
          ? 'Pengaturan tersimpan di Orange Pi'
          : 'Gagal menyimpan: $err',
    );
  }

  Future<void> _calibrateActual() async {
    final val = double.tryParse(_calCtrl.text.trim().replaceAll(',', '.'));
    if (val == null) {
      _toast('Masukkan suhu termometer referensi yang valid (contoh: 30.0)');
      return;
    }
    setState(() => _calibrating = true);
    final err = await widget.state.calibrateToActualTemp(val);
    if (!mounted) return;
    setState(() => _calibrating = false);
    if (err == null) _calCtrl.clear();
    _toast(err == null ? 'Kalibrasi suhu tersimpan' : 'Gagal kalibrasi: $err');
  }

  Future<void> _resetCalibration() async {
    setState(() => _calibrating = true);
    final err = await widget.state.resetTempCalibration();
    if (!mounted) return;
    setState(() => _calibrating = false);
    _toast(
      err == null ? 'Offset kalibrasi di-reset ke 0°C' : 'Gagal reset: $err',
    );
  }

  static String _dec(double v, [int digits = 1]) =>
      v.toStringAsFixed(digits).replaceAll('.', ',');

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg),
            children: [
              // Koneksi Orange Pi One
              const SectionLabel('Koneksi Orange Pi One'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(Gap.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _urlCtrl,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          labelText: 'Alamat Server / Domain',
                          hintText: 'https://kosabangsa.crashyet.tech',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: Gap.sm),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              s.server == ServerStatus.online
                                  ? 'Terhubung (${s.simulationMode ? 'Simulasi' : 'Hardware'})'
                                  : (s.lastError ?? 'Belum terhubung'),
                              style: AppText.small.copyWith(
                                color: s.server == ServerStatus.online
                                    ? AppColors.success
                                    : AppColors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          OutlinedButton(
                            onPressed: _connecting ? null : _connectServer,
                            child: Text(
                              _connecting ? 'Menghubungkan…' : 'Hubungkan',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // Misting Asap Cair
              const SectionLabel('Misting Asap Cair'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      title: const Text('Timer mulai semprot'),
                      subtitle: const Text(
                        'Waktu setelah tombol START (menit)',
                      ),
                      trailing: ValueStepper(
                        value: '${_dec(s.mistDelayMin, 0)} mnt',
                        what: 'timer misting',
                        onMinus: () => s.changeMistDelayMin(-1),
                        onPlus: () => s.changeMistDelayMin(1),
                      ),
                    ),
                    const Divider(indent: Gap.page),
                    ListTile(
                      title: const Text('Durasi pompa menyala'),
                      subtitle: const Text('Lama semprot pompa Sanyo (detik)'),
                      trailing: ValueStepper(
                        value: '${_dec(s.sprayDurationSec, 1)} dtk',
                        what: 'durasi semprot',
                        onMinus: () => s.changeSprayDurationSec(-0.5),
                        onPlus: () => s.changeSprayDurationSec(0.5),
                      ),
                    ),
                  ],
                ),
              ),

              // Motor VFD (PWM Pin 7)
              const SectionLabel('Motor VFD (PWM Pin 7)'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      title: const Text('Batas Maks PWM fisik'),
                      subtitle: Text(
                        '100% di aplikasi = ${_dec(s.vfdMaxPwmDuty, 0)}% PWM Pin 7',
                      ),
                      trailing: ValueStepper(
                        value: '${_dec(s.vfdMaxPwmDuty, 0)}%',
                        what: 'batas maks PWM',
                        onMinus: () => s.changeVfdMaxPwm(-1),
                        onPlus: () => s.changeVfdMaxPwm(1),
                      ),
                    ),
                    const Divider(indent: Gap.page),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        Gap.page,
                        Gap.md,
                        Gap.page,
                        Gap.md,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Langkah tombol +/− kecepatan (%)',
                            style: AppText.body.copyWith(
                              color: AppColors.onSurface,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: Gap.sm),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<int>(
                              segments: const [
                                ButtonSegment(value: 1, label: Text('1%')),
                                ButtonSegment(value: 5, label: Text('5%')),
                                ButtonSegment(value: 10, label: Text('10%')),
                              ],
                              selected: {s.speedStep},
                              showSelectedIcon: false,
                              onSelectionChanged: (v) =>
                                  s.setSpeedStep(v.first),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Suhu & Proteksi Overheat
              const SectionLabel('Suhu & Proteksi'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      title: const Text('Batas suhu maksimum'),
                      subtitle: const Text('Alarm aktif di atas suhu ini'),
                      trailing: ValueStepper(
                        value: '${s.maxTemp.round()}°C',
                        what: 'batas suhu',
                        onMinus: () => s.changeMaxTemp(-5),
                        onPlus: () => s.changeMaxTemp(5),
                      ),
                    ),
                    const Divider(indent: Gap.page),
                    SwitchListTile(
                      value: s.autoCutoff,
                      onChanged: (_) => s.toggleCutoff(),
                      title: const Text('Putus daya otomatis'),
                      subtitle: const Text(
                        'Hentikan sesi saat suhu melewati batas maksimum',
                      ),
                    ),
                    const Divider(indent: Gap.page),
                    SwitchListTile(
                      value: s.alarmSound,
                      onChanged: (_) => s.toggleAlarmSound(),
                      title: const Text('Bunyi dan getar alarm'),
                    ),
                    const Divider(indent: Gap.page),
                    Padding(
                      padding: const EdgeInsets.all(Gap.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Kalibrasi Sensor MAX31855',
                            style: AppText.body.copyWith(
                              color: AppColors.onSurface,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Offset aktif: ${s.tempOffsetC >= 0 ? '+' : ''}${_dec(s.tempOffsetC, 2)}°C',
                            style: AppText.small.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: Gap.sm),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _calCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: const InputDecoration(
                                    hintText: 'Suhu asli (°C)',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: Gap.sm),
                              OutlinedButton(
                                onPressed: _calibrating
                                    ? null
                                    : _calibrateActual,
                                child: const Text('Samakan'),
                              ),
                              const SizedBox(width: Gap.xs),
                              TextButton(
                                onPressed: _calibrating
                                    ? null
                                    : _resetCalibration,
                                child: const Text('Reset 0'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Tombol simpan selalu terlihat di bawah.
        Container(
          padding: const EdgeInsets.fromLTRB(
            Gap.page,
            Gap.sm,
            Gap.page,
            Gap.sm,
          ),
          decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.surfaceHigh)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  s.settingsDirty
                      ? 'Ada perubahan belum disimpan'
                      : 'Tersimpan di Orange Pi',
                  style: AppText.small.copyWith(
                    color: s.settingsDirty
                        ? AppColors.secondary
                        : AppColors.onSurfaceVariant,
                  ),
                ),
              ),
              FilledButton(
                onPressed: _saving || !s.settingsDirty ? null : _save,
                child: Text(_saving ? 'Menyimpan…' : 'Simpan'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
