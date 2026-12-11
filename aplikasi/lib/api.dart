import 'dart:convert';

import 'package:http/http.dart' as http;

/// Domain produksi server Orange Pi One (`smoker_controller.py`).
const kDefaultApiUrl = 'https://kosabangsa.crashyet.tech';

/// Alamat server Orange Pi One (`smoker_controller.py`).
/// Default langsung ke `https://kosabangsa.crashyet.tech`.
/// Tetap bisa diganti saat build:
///   flutter run --dart-define=API_URL=http://192.168.1.50:5000
/// atau diubah langsung dari layar Pengaturan di dalam aplikasi.
String defaultApiUrl() {
  const fromEnv = String.fromEnvironment('API_URL');
  if (fromEnv.isNotEmpty) return normalizeApiUrl(fromEnv);
  return kDefaultApiUrl;
}

/// Rapikan URL server (tambah `https://` untuk domain atau `http://` untuk IP lokal,
/// lalu hapus `/` di akhir).
String normalizeApiUrl(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return kDefaultApiUrl;
  if (!s.startsWith('http://') && !s.startsWith('https://')) {
    final isLocal =
        s.startsWith('localhost') ||
        s.startsWith('127.') ||
        s.startsWith('10.') ||
        s.startsWith('192.168.') ||
        RegExp(r'^172\.(1[6-9]|2\d|3[0-1])\.').hasMatch(s);
    s = '${isLocal ? 'http' : 'https'}://$s';
  }
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

// ------------------------------------------------------------------ model

enum MachineState {
  idle,
  running,
  estop;

  static MachineState fromApi(String? raw) => switch (raw?.toUpperCase()) {
    'RUNNING' => MachineState.running,
    'E-STOP' || 'ESTOP' => MachineState.estop,
    _ => MachineState.idle,
  };

  String get label => switch (this) {
    MachineState.idle => 'IDLE',
    MachineState.running => 'RUNNING',
    MachineState.estop => 'E-STOP',
  };
}

class RelayOutputs {
  const RelayOutputs({
    this.vfdRelay = false,
    this.fansRelay = false,
    this.solenoidValve = false,
    this.waterPump = false,
  });

  final bool vfdRelay;
  final bool fansRelay;
  final bool solenoidValve;
  final bool waterPump;

  factory RelayOutputs.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const RelayOutputs();
    return RelayOutputs(
      vfdRelay: j['vfd_relay'] == true,
      fansRelay: j['fans_relay'] == true,
      solenoidValve: j['solenoid_valve'] == true,
      waterPump: j['water_pump'] == true,
    );
  }
}

class MistingInfo {
  const MistingInfo({
    this.active = false,
    this.stage = 'IDLE',
    this.trigger,
    this.remainingSeconds = 0.0,
    this.sprayDurationConfigSec = 1.0,
    this.triggerDelayMin = 10.0,
    this.sessionElapsedSec = 0.0,
    this.countdownToSpraySec = 0.0,
    this.triggerExecuted = false,
  });

  final bool active;
  final String stage;
  final String? trigger;
  final double remainingSeconds;
  final double sprayDurationConfigSec;
  final double triggerDelayMin;
  final double sessionElapsedSec;
  final double countdownToSpraySec;
  final bool triggerExecuted;

  factory MistingInfo.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const MistingInfo();
    return MistingInfo(
      active: j['active'] == true,
      stage: (j['stage'] as String?) ?? 'IDLE',
      trigger: j['trigger'] as String?,
      remainingSeconds: (j['remaining_seconds'] as num?)?.toDouble() ?? 0.0,
      sprayDurationConfigSec:
          (j['spray_duration_config_sec'] as num?)?.toDouble() ?? 1.0,
      triggerDelayMin: (j['trigger_delay_min'] as num?)?.toDouble() ?? 10.0,
      sessionElapsedSec: (j['session_elapsed_sec'] as num?)?.toDouble() ?? 0.0,
      countdownToSpraySec:
          (j['countdown_to_spray_sec'] as num?)?.toDouble() ?? 0.0,
      triggerExecuted: j['trigger_executed'] == true,
    );
  }
}

class AlarmSnapshot {
  const AlarmSnapshot({
    this.active = false,
    this.id,
    this.type,
    this.seq = 0,
    this.muted = false,
    this.stopped = false,
    this.triggeredAt,
    this.tempC,
    this.maxTempC = 120.0,
    this.autoCutoff = true,
  });

  final bool active;
  final int? id;
  final String? type; // 'OVERHEAT' | 'ESTOP'
  final int seq;
  final bool muted;
  final bool stopped;
  final DateTime? triggeredAt;
  final double? tempC;
  final double maxTempC;
  final bool autoCutoff;

  factory AlarmSnapshot.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const AlarmSnapshot();
    final rawAt = j['triggered_at'] as String?;
    return AlarmSnapshot(
      active: j['active'] == true,
      id: (j['id'] as num?)?.toInt(),
      type: j['type'] as String?,
      seq: (j['seq'] as num?)?.toInt() ?? 0,
      muted: j['muted'] == true,
      stopped: j['stopped'] == true,
      triggeredAt: rawAt == null ? null : DateTime.tryParse(rawAt)?.toLocal(),
      tempC: (j['temp_c'] as num?)?.toDouble(),
      maxTempC: (j['max_temp_c'] as num?)?.toDouble() ?? 120.0,
      autoCutoff: j['auto_cutoff'] != false,
    );
  }
}

class DeviceSettings {
  const DeviceSettings({
    this.maxTemp = 120.0,
    this.autoCutoff = true,
    this.alarmSound = true,
    this.vfdMaxPwmDuty = 5.0,
    this.speedStep = 5,
    this.mistDelayMin = 10.0,
    this.sprayDurationSec = 1.0,
    this.tempOffsetC = 0.0,
  });

  final double maxTemp;
  final bool autoCutoff;
  final bool alarmSound;
  final double vfdMaxPwmDuty;
  final int speedStep;
  final double mistDelayMin;
  final double sprayDurationSec;
  final double tempOffsetC;

  factory DeviceSettings.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const DeviceSettings();
    return DeviceSettings(
      maxTemp: (j['max_temp'] as num?)?.toDouble() ?? 120.0,
      autoCutoff: j['auto_cutoff'] != false,
      alarmSound: j['alarm_sound'] != false,
      vfdMaxPwmDuty: (j['vfd_max_pwm_duty'] as num?)?.toDouble() ?? 5.0,
      speedStep: (j['speed_step'] as num?)?.toInt() ?? 5,
      mistDelayMin: (j['mist_delay_min'] as num?)?.toDouble() ?? 10.0,
      sprayDurationSec: (j['spray_duration_sec'] as num?)?.toDouble() ?? 1.0,
      tempOffsetC: (j['temp_offset_c'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() => {
    'max_temp': maxTemp,
    'auto_cutoff': autoCutoff,
    'alarm_sound': alarmSound,
    'vfd_max_pwm_duty': vfdMaxPwmDuty,
    'speed_step': speedStep,
    'mist_delay_min': mistDelayMin,
    'spray_duration_sec': sprayDurationSec,
    'temp_offset_c': tempOffsetC,
  };
}

class DeviceStatus {
  const DeviceStatus({
    this.state = MachineState.idle,
    this.temperatureC,
    this.rawTemperatureC,
    this.tempOffsetC = 0.0,
    this.internalTempC,
    this.sensorFault,
    this.lastSensorRead = '',
    this.vfdSpeedPercent = 42.0,
    this.vfdMaxPwmDutyPercent = 5.0,
    this.vfdPwmActiveDuty = 0.0,
    this.outputs = const RelayOutputs(),
    this.misting = const MistingInfo(),
    this.alarm = const AlarmSnapshot(),
    this.settings = const DeviceSettings(),
    this.estopReason,
    this.physicalButtonsEnabled = true,
    this.physicalEstopEngaged = false,
    this.uptimeSeconds = 0.0,
    this.simulationMode = false,
  });

  final MachineState state;
  final double? temperatureC;
  final double? rawTemperatureC;
  final double tempOffsetC;
  final double? internalTempC;
  final String? sensorFault;
  final String lastSensorRead;
  final double vfdSpeedPercent;
  final double vfdMaxPwmDutyPercent;
  final double vfdPwmActiveDuty;
  final RelayOutputs outputs;
  final MistingInfo misting;
  final AlarmSnapshot alarm;
  final DeviceSettings settings;
  final String? estopReason;
  final bool physicalButtonsEnabled;
  final bool physicalEstopEngaged;
  final double uptimeSeconds;
  final bool simulationMode;

  factory DeviceStatus.fromJson(Map<String, dynamic> j) => DeviceStatus(
    state: MachineState.fromApi(j['state'] as String?),
    temperatureC: (j['temperature_c'] as num?)?.toDouble(),
    rawTemperatureC: (j['raw_temperature_c'] as num?)?.toDouble(),
    tempOffsetC: (j['temp_offset_c'] as num?)?.toDouble() ?? 0.0,
    internalTempC: (j['internal_temp_c'] as num?)?.toDouble(),
    sensorFault: j['sensor_fault'] as String?,
    lastSensorRead: (j['last_sensor_read'] as String?) ?? '',
    vfdSpeedPercent: (j['vfd_speed_percent'] as num?)?.toDouble() ?? 42.0,
    vfdMaxPwmDutyPercent:
        (j['vfd_max_pwm_duty_percent'] as num?)?.toDouble() ?? 5.0,
    vfdPwmActiveDuty: (j['vfd_pwm_active_duty'] as num?)?.toDouble() ?? 0.0,
    outputs: RelayOutputs.fromJson(j['outputs'] as Map<String, dynamic>?),
    misting: MistingInfo.fromJson(j['misting'] as Map<String, dynamic>?),
    alarm: AlarmSnapshot.fromJson(j['alarm'] as Map<String, dynamic>?),
    settings: DeviceSettings.fromJson(j['settings'] as Map<String, dynamic>?),
    estopReason: j['estop_reason'] as String?,
    physicalButtonsEnabled: j['physical_buttons_enabled'] != false,
    physicalEstopEngaged: j['physical_estop_engaged'] == true,
    uptimeSeconds: (j['uptime_seconds'] as num?)?.toDouble() ?? 0.0,
    simulationMode: j['simulation_mode'] == true,
  );
}

enum LogCategory { control, setting, alarm, system }

class LogEntry {
  const LogEntry({
    required this.createdAt,
    required this.category,
    required this.message,
    required this.source,
  });

  final DateTime createdAt;
  final LogCategory category;
  final String message;
  final String source;

  factory LogEntry.fromJson(Map<String, dynamic> j) {
    final catName = (j['category'] as String?) ?? 'system';
    final cat = LogCategory.values.firstWhere(
      (c) => c.name == catName,
      orElse: () => LogCategory.system,
    );
    return LogEntry(
      createdAt:
          DateTime.tryParse((j['created_at'] as String?) ?? '')?.toLocal() ??
          DateTime.now(),
      category: cat,
      message: (j['message'] as String?) ?? '',
      source: (j['source'] as String?) ?? 'Sistem',
    );
  }
}

class AlarmRecord {
  const AlarmRecord({
    required this.id,
    required this.triggeredAt,
    required this.alarmType,
    this.tempActual,
    required this.maxTemp,
    required this.vfdSpeedPercent,
    required this.sensor,
    required this.autoCutoff,
    this.mutedAt,
    this.stoppedAt,
    this.resolvedAt,
  });

  final int id;
  final DateTime triggeredAt;
  final String alarmType; // 'OVERHEAT' | 'ESTOP'
  final double? tempActual;
  final double maxTemp;
  final double vfdSpeedPercent;
  final String sensor;
  final bool autoCutoff;
  final DateTime? mutedAt;
  final DateTime? stoppedAt;
  final DateTime? resolvedAt;

  static DateTime? _t(Object? v) =>
      v == null ? null : DateTime.tryParse(v as String)?.toLocal();

  factory AlarmRecord.fromJson(Map<String, dynamic> j) => AlarmRecord(
    id: (j['id'] as num).toInt(),
    triggeredAt: _t(j['triggered_at']) ?? DateTime.now(),
    alarmType: (j['alarm_type'] as String?) ?? 'OVERHEAT',
    tempActual: (j['temp_actual'] as num?)?.toDouble(),
    maxTemp: (j['max_temp'] as num?)?.toDouble() ?? 120.0,
    vfdSpeedPercent: (j['vfd_speed_percent'] as num?)?.toDouble() ?? 0.0,
    sensor: (j['sensor'] as String?) ?? 'MAX31855',
    autoCutoff: j['auto_cutoff'] == true,
    mutedAt: _t(j['muted_at']),
    stoppedAt: _t(j['stopped_at']),
    resolvedAt: _t(j['resolved_at']),
  );
}

class TelemetryPoint {
  const TelemetryPoint(this.time, this.temp, this.speed, [this.pwm = 0.0]);
  final DateTime time;
  final double? temp;
  final double speed;
  final double pwm;
}

class TelemetryHistory {
  const TelemetryHistory({
    required this.from,
    required this.to,
    required this.avgTemp,
    required this.peakTemp,
    required this.avgSpeed,
    required this.samples,
    required this.sessionSeconds,
    required this.points,
  });

  final DateTime from;
  final DateTime to;
  final double? avgTemp;
  final double? peakTemp;
  final double? avgSpeed;
  final int samples;
  final int sessionSeconds;
  final List<TelemetryPoint> points;

  factory TelemetryHistory.fromJson(Map<String, dynamic> j) {
    final s = (j['summary'] as Map<String, dynamic>?) ?? const {};
    return TelemetryHistory(
      from: DateTime.parse(j['from'] as String).toLocal(),
      to: DateTime.parse(j['to'] as String).toLocal(),
      avgTemp: (s['avg_temp'] as num?)?.toDouble(),
      peakTemp: (s['peak_temp'] as num?)?.toDouble(),
      avgSpeed: (s['avg_speed'] as num?)?.toDouble(),
      samples: (s['samples'] as num?)?.toInt() ?? 0,
      sessionSeconds: (s['session_seconds'] as num?)?.toInt() ?? 0,
      points: [
        for (final p in (j['points'] as List? ?? const []))
          TelemetryPoint(
            DateTime.parse(
              (p as Map<String, dynamic>)['t'] as String,
            ).toLocal(),
            (p['temp'] as num?)?.toDouble(),
            (p['speed'] as num?)?.toDouble() ?? 0.0,
            (p['pwm'] as num?)?.toDouble() ?? 0.0,
          ),
      ],
    );
  }
}

// ------------------------------------------------------------------ client

class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Antarmuka REST API langsung ke Orange Pi One (`smoker_controller.py`).
abstract class SmokeMonApi {
  String get baseUrl;
  set baseUrl(String url);

  Future<DeviceStatus> getStatus();
  Future<DeviceStatus> startSession();
  Future<DeviceStatus> stopSession();
  Future<DeviceStatus> triggerEstop();
  Future<DeviceStatus> resetEstop();
  Future<DeviceStatus> setVfdSpeed(double speedPercent);
  Future<DeviceStatus> resetMistingTimer();
  Future<DeviceStatus> calibrateTemp({double? actualTempC, double? offsetC});
  Future<DeviceSettings> saveSettings(DeviceSettings s);
  Future<TelemetryHistory> history(String range);
  Future<List<LogEntry>> logs({int limit = 50});
  Future<List<AlarmRecord>> alarms({int limit = 20});
  Future<DeviceStatus?> updateAlarm(int id, String action);
}

class HttpSmokeMonApi implements SmokeMonApi {
  HttpSmokeMonApi({required String baseUrl, http.Client? client})
    : _baseUrl = normalizeApiUrl(baseUrl),
      _client = client ?? http.Client();

  String _baseUrl;
  final http.Client _client;
  static const _timeout = Duration(seconds: 8);

  @override
  String get baseUrl => _baseUrl;

  @override
  set baseUrl(String url) => _baseUrl = normalizeApiUrl(url);

  Uri _u(String path, [Map<String, String>? q]) =>
      Uri.parse('$_baseUrl$path').replace(queryParameters: q);

  Future<dynamic> _send(String method, Uri uri, [Object? body]) async {
    final req = http.Request(method, uri)
      ..headers['Content-Type'] = 'application/json';
    if (body != null) req.body = jsonEncode(body);
    final res = await http.Response.fromStream(
      await _client.send(req).timeout(_timeout),
    );
    final data = res.body.isEmpty
        ? null
        : jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode >= 400) {
      String msg = 'HTTP ${res.statusCode}';
      if (data is Map) {
        if (data['error'] is String) {
          msg = data['error'] as String;
        } else if (data['message'] is String) {
          msg = data['message'] as String;
        }
      }
      throw ApiException(msg);
    }
    return data;
  }

  DeviceStatus _extractStatus(dynamic j) {
    final map = j as Map<String, dynamic>;
    final statusMap = (map['status'] as Map<String, dynamic>?) ?? map;
    return DeviceStatus.fromJson(statusMap);
  }

  @override
  Future<DeviceStatus> getStatus() async => DeviceStatus.fromJson(
    await _send('GET', _u('/api/status')) as Map<String, dynamic>,
  );

  @override
  Future<DeviceStatus> startSession() async =>
      _extractStatus(await _send('POST', _u('/api/start')));

  @override
  Future<DeviceStatus> stopSession() async =>
      _extractStatus(await _send('POST', _u('/api/stop')));

  @override
  Future<DeviceStatus> triggerEstop() async =>
      _extractStatus(await _send('POST', _u('/api/estop')));

  @override
  Future<DeviceStatus> resetEstop() async =>
      _extractStatus(await _send('POST', _u('/api/reset')));

  @override
  Future<DeviceStatus> setVfdSpeed(double speedPercent) async => _extractStatus(
    await _send('POST', _u('/api/speed'), {'speed': speedPercent}),
  );

  @override
  Future<DeviceStatus> resetMistingTimer() async => _extractStatus(
    await _send('POST', _u('/api/misting-config'), {'reset_trigger': true}),
  );

  @override
  Future<DeviceStatus> calibrateTemp({
    double? actualTempC,
    double? offsetC,
  }) async {
    final body = <String, dynamic>{
      if (actualTempC != null) 'actual_temp_c': actualTempC,
      if (offsetC != null) 'offset_c': offsetC,
    };
    return _extractStatus(await _send('POST', _u('/api/calibration'), body));
  }

  @override
  Future<DeviceSettings> saveSettings(DeviceSettings s) async {
    final j =
        await _send('PUT', _u('/api/settings'), s.toJson())
            as Map<String, dynamic>;
    return DeviceSettings.fromJson(j['settings'] as Map<String, dynamic>?);
  }

  @override
  Future<TelemetryHistory> history(String range) async =>
      TelemetryHistory.fromJson(
        await _send('GET', _u('/api/history', {'range': range}))
            as Map<String, dynamic>,
      );

  @override
  Future<List<LogEntry>> logs({int limit = 50}) async {
    final raw = await _send('GET', _u('/api/logs', {'limit': '$limit'}));
    final list = raw is Map
        ? (raw['logs'] as List? ?? const [])
        : (raw as List);
    return [for (final j in list) LogEntry.fromJson(j as Map<String, dynamic>)];
  }

  @override
  Future<List<AlarmRecord>> alarms({int limit = 20}) async {
    final raw = await _send('GET', _u('/api/alarms', {'limit': '$limit'}));
    final list = raw is Map
        ? (raw['alarms'] as List? ?? const [])
        : (raw as List);
    return [
      for (final j in list) AlarmRecord.fromJson(j as Map<String, dynamic>),
    ];
  }

  @override
  Future<DeviceStatus?> updateAlarm(int id, String action) async {
    final raw = await _send('PATCH', _u('/api/alarms/$id'), {'action': action});
    if (raw is Map<String, dynamic> && raw['status'] is Map<String, dynamic>) {
      return DeviceStatus.fromJson(raw['status'] as Map<String, dynamic>);
    }
    return null;
  }
}
