import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets.dart';

const _ranges = {
  '15m': '15 mnt',
  '1h': '1 jam',
  '6h': '6 jam',
  '24h': '24 jam',
};

/// Layar Riwayat: membaca telemetri, alarm, dan log langsung dari SQLite Orange Pi One.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.state, required this.visible});
  final ChamberState state;
  final bool visible;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _range = '15m';
  TelemetryHistory? _history;
  List<LogEntry> _logs = const [];
  List<AlarmRecord> _alarms = const [];
  bool _loading = false;
  String? _error;
  Timer? _refresh;
  int _logLimit = 30;

  SmokeMonApi? get _api => widget.state.api;

  @override
  void initState() {
    super.initState();
    if (widget.visible) _activate();
  }

  @override
  void didUpdateWidget(HistoryScreen old) {
    super.didUpdateWidget(old);
    if (widget.visible && !old.visible) _activate();
    if (!widget.visible && old.visible) _refresh?.cancel();
  }

  @override
  void dispose() {
    _refresh?.cancel();
    super.dispose();
  }

  void _activate() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.visible) _load();
    });
    _refresh?.cancel();
    _refresh = Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  Future<void> _load() async {
    final api = _api;
    if (api == null || _loading) return;
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        api.history(_range),
        api.logs(limit: _logLimit),
        api.alarms(limit: 10),
      ]);
      if (!mounted) return;
      setState(() {
        _history = results[0] as TelemetryHistory;
        _logs = results[1] as List<LogEntry>;
        _alarms = results[2] as List<AlarmRecord>;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiException
              ? e.message
              : 'Orange Pi tidak terjangkau',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = _history;
    final tempScaleMax = math.max(
      100.0,
      ((math.max(h?.peakTemp ?? 0.0, widget.state.maxTemp) / 25.0).ceil() *
              25.0)
          .clamp(100.0, 350.0),
    );
    final tempMid = (tempScaleMax / 2).round();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.lg),
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.md),
              child: Material(
                color: AppColors.errorContainer,
                borderRadius: BorderRadius.circular(Radii.sm),
                child: ListTile(
                  leading: const Icon(
                    Icons.cloud_off,
                    color: AppColors.onErrorContainer,
                  ),
                  title: Text(
                    'Riwayat tidak bisa dimuat',
                    style: AppText.body.copyWith(
                      color: AppColors.onErrorContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    _error!,
                    style: AppText.small.copyWith(
                      color: AppColors.onErrorContainer,
                    ),
                  ),
                  trailing: TextButton(
                    onPressed: _load,
                    child: const Text('Coba lagi'),
                  ),
                ),
              ),
            ),

          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: [
                for (final e in _ranges.entries)
                  ButtonSegment(value: e.key, label: Text(e.value)),
              ],
              selected: {_range},
              showSelectedIcon: false,
              onSelectionChanged: (v) {
                setState(() => _range = v.first);
                _load();
              },
            ),
          ),
          const SizedBox(height: Gap.md),

          // Ringkasan + grafik
          Card(
            child: Padding(
              padding: const EdgeInsets.all(Gap.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _stat(
                          'Rata-rata suhu',
                          h?.avgTemp == null ? '–' : '${_dec(h!.avgTemp!)}°C',
                        ),
                      ),
                      Expanded(
                        child: _stat(
                          'Suhu tertinggi',
                          h?.peakTemp == null ? '–' : '${_dec(h!.peakTemp!)}°C',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.md),
                  Row(
                    children: [
                      Expanded(
                        child: _stat(
                          'Rata-rata VFD',
                          h?.avgSpeed == null ? '–' : '${_dec(h!.avgSpeed!)}%',
                        ),
                      ),
                      Expanded(
                        child: _stat(
                          'Lama menyala',
                          _duration(h?.sessionSeconds ?? 0),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Gap.md),
                  const Divider(),
                  const SizedBox(height: Gap.md),
                  if (h == null || h.points.isEmpty)
                    SizedBox(
                      height: 120,
                      child: Center(
                        child: Text(
                          h == null
                              ? (_loading ? 'Memuat…' : 'Belum ada data')
                              : 'Belum ada rekaman di rentang ini',
                          style: AppText.body.copyWith(
                            color: AppColors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  else ...[
                    _chartTitle('Suhu Chamber', '°C', AppColors.secondary),
                    _Chart(
                      history: h,
                      value: (p) => p.temp,
                      max: tempScaleMax,
                      color: AppColors.secondary,
                      labels: ['${tempScaleMax.round()}', '$tempMid', '0'],
                    ),
                    const SizedBox(height: Gap.md),
                    _chartTitle('Kecepatan VFD', '%', AppColors.primary),
                    _Chart(
                      history: h,
                      value: (p) => p.speed,
                      max: 100.0,
                      color: AppColors.primary,
                      labels: const ['100', '50', '0'],
                    ),
                    const SizedBox(height: Gap.xs),
                    Padding(
                      padding: const EdgeInsets.only(left: 40),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          for (var i = 0; i < 3; i++)
                            Text(
                              _hm(
                                h.from.add(
                                  Duration(
                                    milliseconds:
                                        (h.to
                                                    .difference(h.from)
                                                    .inMilliseconds *
                                                i /
                                                2)
                                            .round(),
                                  ),
                                ),
                              ),
                              style: AppText.time.copyWith(
                                color: AppColors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SectionLabel('Alarm & E-STOP'),
          if (_alarms.isEmpty)
            _muted('Belum ada riwayat alarm.')
          else
            Card(
              child: Column(
                children: [
                  for (final (i, a) in _alarms.indexed) ...[
                    if (i > 0) const Divider(indent: Gap.page),
                    _alarmTile(a),
                  ],
                ],
              ),
            ),

          const SectionLabel('Aktivitas'),
          if (_logs.isEmpty)
            _muted('Belum ada aktivitas.')
          else
            Card(child: Column(children: _logTiles())),
          if (_logs.length >= _logLimit)
            Center(
              child: TextButton(
                onPressed: () {
                  _logLimit += 30;
                  _load();
                },
                child: const Text('Tampilkan lebih banyak'),
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- bagian

  Widget _stat(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: AppText.small.copyWith(color: AppColors.onSurfaceVariant),
      ),
      const SizedBox(height: 2),
      Text(value, style: AppText.value.copyWith(color: AppColors.onSurface)),
    ],
  );

  Widget _chartTitle(String name, String unit, Color color) => Padding(
    padding: const EdgeInsets.only(bottom: Gap.sm),
    child: Row(
      children: [
        Container(width: 12, height: 3, color: color),
        const SizedBox(width: 6),
        Text(
          '$name ($unit)',
          style: AppText.small.copyWith(
            color: AppColors.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  Widget _muted(String text) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Text(
      text,
      style: AppText.body.copyWith(color: AppColors.onSurfaceVariant),
    ),
  );

  Widget _alarmTile(AlarmRecord a) {
    final isEstop = a.alarmType == 'ESTOP';
    final open = a.resolvedAt == null && a.stoppedAt == null;
    final notes = [
      if (isEstop)
        a.sensor
      else ...[
        if (a.stoppedAt != null)
          'unit dimatikan'
        else if (a.resolvedAt != null)
          'suhu kembali normal'
        else
          'masih aktif',
        if (a.autoCutoff) 'putus daya otomatis',
        if (a.mutedAt != null) 'disenyapkan',
      ],
    ];
    final title = isEstop
        ? 'E-STOP Darurat'
        : '${a.tempActual == null ? '–' : _dec(a.tempActual!)}°C, batas ${a.maxTemp.round()}°C';

    return ListTile(
      leading: Icon(
        isEstop
            ? Icons.emergency_rounded
            : (open ? Icons.warning_amber_rounded : Icons.check_circle_outline),
        color: (open || isEstop) ? AppColors.error : AppColors.onSurfaceVariant,
      ),
      title: Text(title),
      subtitle: Text(_cap(notes.join(', '))),
      trailing: Text(
        '${_day(a.triggeredAt)}\n${_hm(a.triggeredAt)}',
        textAlign: TextAlign.end,
        style: AppText.time.copyWith(color: AppColors.onSurfaceVariant),
      ),
    );
  }

  /// Log dikelompokkan per hari, jam di kiri seperti buku catatan.
  List<Widget> _logTiles() {
    final out = <Widget>[];
    String? lastDay;
    for (final e in _logs) {
      final day = _day(e.createdAt);
      if (day != lastDay) {
        if (out.isNotEmpty) out.add(const Divider());
        out.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Gap.page,
              Gap.md,
              Gap.page,
              Gap.xs,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                day,
                style: AppText.section.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        );
        lastDay = day;
      }
      out.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Gap.page,
            Gap.sm,
            Gap.page,
            Gap.sm,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 44,
                child: Text(
                  _hm(e.createdAt),
                  style: AppText.time.copyWith(
                    color: AppColors.onSurfaceVariant,
                    height: 20 / 12,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.message,
                      style: AppText.body.copyWith(
                        color: e.category == LogCategory.alarm
                            ? AppColors.error
                            : AppColors.onSurface,
                      ),
                    ),
                    Text(
                      e.source,
                      style: AppText.small.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    out.add(const SizedBox(height: Gap.sm));
    return out;
  }

  // ---------------------------------------------------------------- format

  static String _two(int v) => v.toString().padLeft(2, '0');
  static String _hm(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';
  static String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  static String _day(DateTime t) {
    final now = DateTime.now();
    final d = DateTime(t.year, t.month, t.day);
    final diff = DateTime(now.year, now.month, now.day).difference(d).inDays;
    if (diff == 0) return 'Hari ini';
    if (diff == 1) return 'Kemarin';
    return '${t.day} ${_months[t.month - 1]}';
  }

  static String _dec(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

  static String _duration(int s) =>
      '${_two(s ~/ 3600)}:${_two(s % 3600 ~/ 60)}:${_two(s % 60)}';
}

/// Grafik garis sederhana dengan label skala di kiri.
class _Chart extends StatelessWidget {
  const _Chart({
    required this.history,
    required this.value,
    required this.max,
    required this.color,
    required this.labels,
  });
  final TelemetryHistory history;
  final double? Function(TelemetryPoint) value;
  final double max;
  final Color color;
  final List<String> labels;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 96,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 40,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final l in labels)
                Text(
                  l,
                  style: AppText.time.copyWith(
                    color: AppColors.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: CustomPaint(painter: _LinePainter(history, value, max, color)),
        ),
      ],
    ),
  );
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.h, this.value, this.max, this.color);
  final TelemetryHistory h;
  final double? Function(TelemetryPoint) value;
  final double max;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 7.0;
    final top = pad, bottom = size.height - pad;
    final grid = Paint()
      ..color = AppColors.surfaceHigh
      ..strokeWidth = 1;
    for (final y in [top, (top + bottom) / 2, bottom]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final span = math.max(
      1.0,
      h.to.difference(h.from).inMilliseconds.toDouble(),
    );
    final pts = <Offset>[];
    for (final p in h.points) {
      final v = value(p);
      if (v == null) continue;
      pts.add(
        Offset(
          (p.time.difference(h.from).inMilliseconds / span).clamp(0.0, 1.0) *
              size.width,
          bottom - (bottom - top) * (v / max).clamp(0.0, 1.0),
        ),
      );
    }
    if (pts.isEmpty) return;

    final line = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      line.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(pts.last, 3, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.h != h || old.max != max;
}
