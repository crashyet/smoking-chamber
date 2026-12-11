import 'package:smoking_chamber/api.dart';

/// API palsu di memori yang meniru REST API Orange Pi One (`smoker_controller.py`).
class FakeApi implements SmokeMonApi {
  bool offline = false;
  String _baseUrl = kDefaultApiUrl;

  MachineState machineState = MachineState.idle;
  double? tempC = 32.5;
  double? rawTempC = 32.5;
  double? internalTempC = 31.0;
  String? sensorFault;
  double vfdSpeedPercent = 42.0;
  bool physicalEstopEngaged = false;
  String? estopReason;
  bool mistTriggerExecuted = false;
  double sessionElapsedSec = 0.0;

  DeviceSettings settings = const DeviceSettings(
    maxTemp: 120.0,
    autoCutoff: true,
    alarmSound: true,
    vfdMaxPwmDuty: 5.0,
    speedStep: 5,
    mistDelayMin: 10.0,
    sprayDurationSec: 1.0,
    tempOffsetC: 0.0,
  );

  bool alarmActive = false;
  int? alarmId;
  String? alarmType;
  int alarmSeq = 0;
  bool alarmMuted = false;
  bool alarmStopped = false;
  DateTime? alarmAt;
  double? alarmTemp;

  final alarmActions = <String>[];
  final logEntries = <LogEntry>[];
  final alarmRecords = <AlarmRecord>[];

  @override
  String get baseUrl => _baseUrl;

  @override
  set baseUrl(String url) => _baseUrl = normalizeApiUrl(url);

  void _check() {
    if (offline) throw Exception('offline');
  }

  void _addLog(LogCategory cat, String msg, [String source = 'WEB_API']) {
    logEntries.insert(
      0,
      LogEntry(
        createdAt: DateTime.now(),
        category: cat,
        message: msg,
        source: source,
      ),
    );
  }

  /// Helper test: simulasikan suhu melewati batas (Overheat).
  void triggerSimulatedOverheat(double hotTemp) {
    tempC = hotTemp;
    rawTempC = hotTemp - settings.tempOffsetC;
    alarmActive = true;
    alarmType = 'OVERHEAT';
    alarmSeq++;
    alarmId = alarmSeq;
    alarmMuted = !settings.alarmSound;
    alarmStopped = false;
    alarmAt = DateTime.now();
    alarmTemp = hotTemp;
    alarmRecords.insert(
      0,
      AlarmRecord(
        id: alarmId!,
        triggeredAt: alarmAt!,
        alarmType: 'OVERHEAT',
        tempActual: hotTemp,
        maxTemp: settings.maxTemp,
        vfdSpeedPercent: vfdSpeedPercent,
        sensor: 'MAX31855 Type-K (SPI0)',
        autoCutoff: settings.autoCutoff,
      ),
    );
    _addLog(
      LogCategory.alarm,
      'ALARM OVERHEAT: suhu ${hotTemp.toStringAsFixed(1)}°C melewati batas ${settings.maxTemp.round()}°C',
      'Proteksi Termal',
    );
  }

  DeviceStatus _snapshot() {
    final running = machineState == MachineState.running;
    final activePwm = running
        ? double.parse(
            ((vfdSpeedPercent / 100.0) * settings.vfdMaxPwmDuty)
                .toStringAsFixed(2),
          )
        : 0.0;
    final delaySec = settings.mistDelayMin * 60.0;
    final countdown = running && !mistTriggerExecuted
        ? (delaySec - sessionElapsedSec).clamp(0.0, delaySec)
        : 0.0;

    return DeviceStatus(
      state: machineState,
      temperatureC: tempC,
      rawTemperatureC: rawTempC,
      tempOffsetC: settings.tempOffsetC,
      internalTempC: internalTempC,
      sensorFault: sensorFault,
      lastSensorRead: DateTime.now().toIso8601String(),
      vfdSpeedPercent: vfdSpeedPercent,
      vfdMaxPwmDutyPercent: settings.vfdMaxPwmDuty,
      vfdPwmActiveDuty: activePwm,
      outputs: RelayOutputs(
        vfdRelay: running,
        fansRelay: running,
        solenoidValve: false,
        waterPump: false,
      ),
      misting: MistingInfo(
        active: false,
        stage: 'IDLE',
        sprayDurationConfigSec: settings.sprayDurationSec,
        triggerDelayMin: settings.mistDelayMin,
        sessionElapsedSec: running ? sessionElapsedSec : 0.0,
        countdownToSpraySec: countdown,
        triggerExecuted: mistTriggerExecuted,
      ),
      alarm: AlarmSnapshot(
        active: alarmActive,
        id: alarmId,
        type: alarmType,
        seq: alarmSeq,
        muted: alarmMuted,
        stopped: alarmStopped,
        triggeredAt: alarmAt,
        tempC: alarmTemp,
        maxTempC: settings.maxTemp,
        autoCutoff: settings.autoCutoff,
      ),
      settings: settings,
      estopReason: estopReason,
      physicalButtonsEnabled: true,
      physicalEstopEngaged: physicalEstopEngaged,
      uptimeSeconds: 120.0,
      simulationMode: true,
    );
  }

  @override
  Future<DeviceStatus> getStatus() async {
    _check();
    return _snapshot();
  }

  @override
  Future<DeviceStatus> startSession() async {
    _check();
    if (machineState == MachineState.estop) {
      throw ApiException('Cannot start: System is in E-STOP.');
    }
    machineState = MachineState.running;
    mistTriggerExecuted = false;
    sessionElapsedSec = 0.0;
    _addLog(LogCategory.control, 'Sesi dimulai (IDLE -> RUNNING)');
    return _snapshot();
  }

  @override
  Future<DeviceStatus> stopSession() async {
    _check();
    if (machineState != MachineState.running) {
      throw ApiException('System is already IDLE.');
    }
    machineState = MachineState.idle;
    sessionElapsedSec = 0.0;
    _addLog(LogCategory.control, 'Sesi dihentikan (RUNNING -> IDLE)');
    return _snapshot();
  }

  @override
  Future<DeviceStatus> triggerEstop() async {
    _check();
    machineState = MachineState.estop;
    estopReason = 'Remote E-STOP via Web / Mobile API';
    alarmActive = true;
    alarmType = 'ESTOP';
    alarmSeq++;
    alarmId = alarmSeq;
    alarmStopped = true;
    alarmAt = DateTime.now();
    alarmTemp = tempC;
    alarmRecords.insert(
      0,
      AlarmRecord(
        id: alarmId!,
        triggeredAt: alarmAt!,
        alarmType: 'ESTOP',
        tempActual: tempC,
        maxTemp: settings.maxTemp,
        vfdSpeedPercent: vfdSpeedPercent,
        sensor: estopReason!,
        autoCutoff: true,
        stoppedAt: alarmAt,
      ),
    );
    _addLog(LogCategory.alarm, 'E-STOP AKTIF: $estopReason', 'E-STOP');
    return _snapshot();
  }

  @override
  Future<DeviceStatus> resetEstop() async {
    _check();
    if (physicalEstopEngaged) {
      throw ApiException('Physical E-STOP button on Pin 33 is still engaged!');
    }
    machineState = MachineState.idle;
    estopReason = null;
    if (alarmType == 'ESTOP') {
      alarmActive = false;
      alarmType = null;
      alarmStopped = false;
    }
    _addLog(LogCategory.control, 'E-STOP di-reset ke IDLE');
    return _snapshot();
  }

  @override
  Future<DeviceStatus> setVfdSpeed(double speedPercent) async {
    _check();
    if (machineState == MachineState.estop) {
      throw ApiException('Cannot adjust VFD speed while in E-STOP.');
    }
    vfdSpeedPercent = speedPercent.clamp(0.0, 100.0);
    _addLog(
      LogCategory.control,
      'Kecepatan VFD diubah ke ${vfdSpeedPercent.round()}%',
    );
    return _snapshot();
  }

  @override
  Future<DeviceStatus> resetMistingTimer() async {
    _check();
    mistTriggerExecuted = false;
    sessionElapsedSec = 0.0;
    _addLog(
      LogCategory.setting,
      'Pengaturan misting: timer di-reset dari 00:00',
    );
    return _snapshot();
  }

  @override
  Future<DeviceStatus> calibrateTemp({
    double? actualTempC,
    double? offsetC,
  }) async {
    _check();
    final newOffset = actualTempC != null && rawTempC != null
        ? double.parse((actualTempC - rawTempC!).toStringAsFixed(2))
        : (offsetC ?? 0.0);
    settings = DeviceSettings(
      maxTemp: settings.maxTemp,
      autoCutoff: settings.autoCutoff,
      alarmSound: settings.alarmSound,
      vfdMaxPwmDuty: settings.vfdMaxPwmDuty,
      speedStep: settings.speedStep,
      mistDelayMin: settings.mistDelayMin,
      sprayDurationSec: settings.sprayDurationSec,
      tempOffsetC: newOffset,
    );
    if (rawTempC != null) tempC = rawTempC! + newOffset;
    _addLog(LogCategory.setting, 'Kalibrasi suhu diatur: offset $newOffset°C');
    return _snapshot();
  }

  @override
  Future<DeviceSettings> saveSettings(DeviceSettings s) async {
    _check();
    settings = s;
    _addLog(
      LogCategory.setting,
      'Pengaturan disimpan: batas suhu ${s.maxTemp.round()}°C, maks PWM ${s.vfdMaxPwmDuty}%',
      'Pengaturan',
    );
    return settings;
  }

  @override
  Future<TelemetryHistory> history(String range) async {
    _check();
    final now = DateTime.now();
    return TelemetryHistory(
      from: now.subtract(const Duration(minutes: 15)),
      to: now,
      avgTemp: 46.5,
      peakTemp: 52.0,
      avgSpeed: 50.0,
      samples: 12,
      sessionSeconds: 600,
      points: [
        TelemetryPoint(
          now.subtract(const Duration(minutes: 10)),
          42.0,
          50.0,
          10.0,
        ),
        TelemetryPoint(now, 52.0, 50.0, 10.0),
      ],
    );
  }

  @override
  Future<List<LogEntry>> logs({int limit = 50}) async {
    _check();
    return logEntries.take(limit).toList();
  }

  @override
  Future<List<AlarmRecord>> alarms({int limit = 20}) async {
    _check();
    return alarmRecords.take(limit).toList();
  }

  @override
  Future<DeviceStatus?> updateAlarm(int id, String action) async {
    _check();
    alarmActions.add('$id:$action');
    if (action == 'mute') alarmMuted = true;
    if (action == 'unmute') alarmMuted = false;
    if (action == 'stop') {
      alarmStopped = true;
      machineState = MachineState.idle;
    }
    if (action == 'resolve') {
      alarmActive = false;
    }
    return _snapshot();
  }
}
