import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'api.dart';

/// Status koneksi ke Orange Pi One (`smoker_controller.py` di port 5000).
enum ServerStatus { connecting, online, offline }

/// State perangkat nyata yang disinkronkan secara real-time dengan Orange Pi One.
class ChamberState extends ChangeNotifier {
  ChamberState({this.api});

  final SmokeMonApi? api;

  static const sensorName = 'MAX31855 Type-K (SPI0)';

  // Koneksi
  ServerStatus server = ServerStatus.connecting;
  String? lastError;
  bool _polling = false;
  Timer? _pollTimer;
  Timer? _speedDebouncer;
  DateTime? _speedLockUntil;

  // Status hardware real-time dari Orange Pi One
  MachineState machineState = MachineState.idle;
  double? tempActual;
  double? rawTemp;
  double? internalTemp;
  double tempOffsetC = 0.0;
  String? sensorFault;
  String lastSensorRead = '';
  double vfdSpeedPercent = 42.0;
  double vfdMaxPwmDutyActive = 5.0;
  double vfdPwmActiveDuty = 0.0;
  RelayOutputs outputs = const RelayOutputs();
  MistingInfo misting = const MistingInfo();
  String? estopReason;
  bool physicalButtonsEnabled = true;
  bool physicalEstopEngaged = false;
  double uptimeSeconds = 0.0;
  bool simulationMode = false;

  // Alarm dari Orange Pi One
  bool alarmActive = false;
  int? alarmId;
  String? alarmType; // 'OVERHEAT' | 'ESTOP'
  int alarmSeq = 0;
  bool alarmMuted = false;
  bool alarmStopped = false;
  DateTime? alarmAt;
  double? alarmTemp;

  // Draft pengaturan (diedit di layar Pengaturan, dikirim via PUT /api/settings)
  double maxTemp = 120.0;
  bool autoCutoff = true;
  bool alarmSound = true;
  double vfdMaxPwmDuty = 5.0;
  int speedStep = 5;
  double mistDelayMin = 10.0;
  double sprayDurationSec = 1.0;
  DeviceSettings? _savedSettings;

  // ---------------------------------------------------------------- getter

  String get serverUrl => api?.baseUrl ?? defaultApiUrl();

  bool get isIdle => machineState == MachineState.idle;
  bool get isRunning => machineState == MachineState.running;
  bool get isEstop => machineState == MachineState.estop;

  bool get overheat => tempActual != null && tempActual! > maxTemp;

  bool get hasSensorFault =>
      sensorFault != null &&
      sensorFault!.isNotEmpty &&
      sensorFault != 'INITIALIZING';

  double get activePwmPreview => double.parse(
    ((vfdSpeedPercent / 100.0) * vfdMaxPwmDutyActive).toStringAsFixed(2),
  );

  DeviceSettings get _draftSettings => DeviceSettings(
    maxTemp: maxTemp,
    autoCutoff: autoCutoff,
    alarmSound: alarmSound,
    vfdMaxPwmDuty: vfdMaxPwmDuty,
    speedStep: speedStep,
    mistDelayMin: mistDelayMin,
    sprayDurationSec: sprayDurationSec,
    tempOffsetC: tempOffsetC,
  );

  bool get settingsDirty {
    final a = _savedSettings;
    final b = _draftSettings;
    if (a == null) return true;
    return (a.maxTemp - b.maxTemp).abs() > 0.01 ||
        a.autoCutoff != b.autoCutoff ||
        a.alarmSound != b.alarmSound ||
        (a.vfdMaxPwmDuty - b.vfdMaxPwmDuty).abs() > 0.01 ||
        a.speedStep != b.speedStep ||
        (a.mistDelayMin - b.mistDelayMin).abs() > 0.01 ||
        (a.sprayDurationSec - b.sprayDurationSec).abs() > 0.01;
  }

  // ------------------------------------------------------------ lifecycle

  /// Mulai polling status real-time dari Orange Pi One setiap 1 detik.
  Future<void> start() async {
    await poll();
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 1), (_) => poll());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _speedDebouncer?.cancel();
    super.dispose();
  }

  /// Ubah alamat IP/URL Orange Pi One secara live dan langsung uji koneksi.
  Future<String?> setServerUrl(String url) async {
    final a = api;
    if (a == null) return 'API tidak dikonfigurasi';
    a.baseUrl = normalizeApiUrl(url);
    server = ServerStatus.connecting;
    lastError = null;
    notifyListeners();
    await poll();
    return server == ServerStatus.online
        ? null
        : (lastError ?? 'Tidak dapat terhubung ke ${a.baseUrl}');
  }

  /// Ambil snapshot terbaru dari `GET /api/status`.
  Future<void> poll() async {
    final a = api;
    if (a == null || _polling) return;
    _polling = true;
    try {
      final st = await a.getStatus();
      _applyStatus(st);
      server = ServerStatus.online;
      lastError = null;
    } on ApiException catch (e) {
      server = ServerStatus.offline;
      lastError = e.message;
    } catch (_) {
      server = ServerStatus.offline;
      lastError = 'Orange Pi tidak terjangkau (${a.baseUrl})';
    } finally {
      _polling = false;
    }
    notifyListeners();
  }

  void _applyStatus(DeviceStatus st) {
    final wasDirty = _savedSettings != null && settingsDirty;

    machineState = st.state;
    tempActual = st.temperatureC;
    rawTemp = st.rawTemperatureC;
    internalTemp = st.internalTempC;
    tempOffsetC = st.tempOffsetC;
    sensorFault = st.sensorFault;
    lastSensorRead = st.lastSensorRead;

    // Jangan menimpa slider saat jari user baru menggeser kecepatan VFD.
    final now = DateTime.now();
    if (_speedLockUntil == null || now.isAfter(_speedLockUntil!)) {
      vfdSpeedPercent = st.vfdSpeedPercent;
    }
    vfdMaxPwmDutyActive = st.vfdMaxPwmDutyPercent;
    vfdPwmActiveDuty = st.vfdPwmActiveDuty;
    outputs = st.outputs;
    misting = st.misting;
    estopReason = st.estopReason;
    physicalButtonsEnabled = st.physicalButtonsEnabled;
    physicalEstopEngaged = st.physicalEstopEngaged;
    uptimeSeconds = st.uptimeSeconds;
    simulationMode = st.simulationMode;

    // Alarm
    alarmActive = st.alarm.active;
    alarmId = st.alarm.id;
    alarmType = st.alarm.type;
    alarmSeq = st.alarm.seq;
    alarmMuted = st.alarm.muted;
    alarmStopped = st.alarm.stopped;
    alarmAt = st.alarm.triggeredAt;
    alarmTemp = st.alarm.tempC;

    // Sinkronisasi pengaturan dari SQLite Orange Pi bila user belum mengedit draft.
    _savedSettings = st.settings;
    if (!wasDirty) {
      _applyDraftFromSettings(st.settings);
    }
  }

  void _applyDraftFromSettings(DeviceSettings s) {
    maxTemp = s.maxTemp;
    autoCutoff = s.autoCutoff;
    alarmSound = s.alarmSound;
    vfdMaxPwmDuty = s.vfdMaxPwmDuty;
    speedStep = s.speedStep;
    mistDelayMin = s.mistDelayMin;
    sprayDurationSec = s.sprayDurationSec;
  }

  // --------------------------------------------------------------- kontrol

  Future<String?> _runCommand(
    Future<DeviceStatus> Function(SmokeMonApi a) fn,
  ) async {
    final a = api;
    if (a == null) return 'Server tidak dikonfigurasi';
    try {
      final st = await fn(a);
      _applyStatus(st);
      server = ServerStatus.online;
      lastError = null;
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      notifyListeners();
      return e.message;
    } catch (_) {
      server = ServerStatus.offline;
      lastError = 'Gagal terhubung ke Orange Pi';
      notifyListeners();
      return 'Orange Pi tidak terjangkau';
    }
  }

  Future<String?> startSession() => _runCommand((a) => a.startSession());

  Future<String?> stopSession() => _runCommand((a) => a.stopSession());

  Future<String?> triggerEstop() => _runCommand((a) => a.triggerEstop());

  Future<String?> resetEstop() => _runCommand((a) => a.resetEstop());

  Future<String?> resetMistingTimer() =>
      _runCommand((a) => a.resetMistingTimer());

  /// Ubah kecepatan VFD (0–100%) dengan debounce 180 ms agar slider halus.
  void setVfdSpeed(double value, {bool immediate = false}) {
    final clamped = double.parse(value.clamp(0.0, 100.0).toStringAsFixed(1));
    vfdSpeedPercent = clamped;
    _speedLockUntil = DateTime.now().add(const Duration(milliseconds: 1200));
    notifyListeners();

    _speedDebouncer?.cancel();
    if (immediate) {
      unawaited(_sendSpeed(clamped));
    } else {
      _speedDebouncer = Timer(
        const Duration(milliseconds: 180),
        () => unawaited(_sendSpeed(clamped)),
      );
    }
  }

  Future<void> _sendSpeed(double value) async {
    await _runCommand((a) => a.setVfdSpeed(value));
  }

  Future<String?> calibrateToActualTemp(double actualTempC) =>
      _runCommand((a) => a.calibrateTemp(actualTempC: actualTempC));

  Future<String?> resetTempCalibration() =>
      _runCommand((a) => a.calibrateTemp(offsetC: 0.0));

  // ------------------------------------------------------------ pengaturan

  void changeMaxTemp(double delta) {
    maxTemp = (maxTemp + delta).clamp(30.0, 350.0);
    notifyListeners();
  }

  void toggleCutoff() {
    autoCutoff = !autoCutoff;
    notifyListeners();
  }

  void toggleAlarmSound() {
    alarmSound = !alarmSound;
    notifyListeners();
  }

  void changeVfdMaxPwm(double delta) {
    vfdMaxPwmDuty = double.parse(
      (vfdMaxPwmDuty + delta).clamp(1.0, 100.0).toStringAsFixed(1),
    );
    notifyListeners();
  }

  void setSpeedStep(int step) {
    if (step == 1 || step == 5 || step == 10) {
      speedStep = step;
      notifyListeners();
    }
  }

  void changeMistDelayMin(double delta) {
    mistDelayMin = double.parse(
      (mistDelayMin + delta).clamp(0.0, 360.0).toStringAsFixed(1),
    );
    notifyListeners();
  }

  void changeSprayDurationSec(double delta) {
    sprayDurationSec = double.parse(
      (sprayDurationSec + delta).clamp(0.5, 600.0).toStringAsFixed(1),
    );
    notifyListeners();
  }

  /// Simpan pengaturan ke SQLite Orange Pi One (`PUT /api/settings`).
  Future<String?> saveSettings() async {
    final a = api;
    if (a == null) return 'Server tidak dikonfigurasi';
    try {
      final saved = await a.saveSettings(_draftSettings);
      _savedSettings = saved;
      _applyDraftFromSettings(saved);
      vfdMaxPwmDutyActive = saved.vfdMaxPwmDuty;
      server = ServerStatus.online;
      lastError = null;
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      server = ServerStatus.offline;
      notifyListeners();
      return 'Orange Pi tidak terjangkau';
    }
  }

  // ----------------------------------------------------------------- alarm

  Future<String?> toggleAlarmMute() async {
    final a = api;
    final id = alarmId;
    alarmMuted = !alarmMuted;
    notifyListeners();
    if (a == null || id == null) return null;
    try {
      final st = await a.updateAlarm(id, alarmMuted ? 'mute' : 'unmute');
      if (st != null) _applyStatus(st);
      notifyListeners();
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return 'Orange Pi tidak terjangkau';
    }
  }

  Future<String?> stopFromAlarm() async {
    final a = api;
    if (a == null) return 'Server tidak dikonfigurasi';
    final id = alarmId;
    if (id != null && alarmType == 'OVERHEAT') {
      try {
        final st = await a.updateAlarm(id, 'stop');
        if (st != null) {
          _applyStatus(st);
        } else {
          await poll();
        }
        notifyListeners();
        return null;
      } on ApiException catch (e) {
        return e.message;
      } catch (_) {
        return 'Orange Pi tidak terjangkau';
      }
    }
    return triggerEstop();
  }
}
