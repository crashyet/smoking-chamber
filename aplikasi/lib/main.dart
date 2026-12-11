import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'screens/alarm_screen.dart';
import 'screens/control_screen.dart';
import 'screens/history_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/splash_screen.dart';
import 'state.dart';
import 'theme.dart';
import 'widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final state = ChamberState(api: HttpSmokeMonApi(baseUrl: defaultApiUrl()));
  state.start();
  runApp(SmokeMonApp(state: state));
}

class SmokeMonApp extends StatelessWidget {
  const SmokeMonApp({super.key, required this.state});
  final ChamberState state;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SmokeMon',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: Builder(
        builder: (context) => SplashScreen(
          onEnter: () => Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(builder: (_) => HomeShell(state: state)),
          ),
        ),
      ),
    );
  }
}

/// Kerangka utama: header, 3 tab, dan navigasi bawah.
/// Membuka layar alarm otomatis saat suhu melewati batas aman.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.state});
  final ChamberState state;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  bool _alarmOpen = false;
  late int _seenAlarm = widget.state.alarmSeq;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_checkAlarm);
  }

  @override
  void dispose() {
    widget.state.removeListener(_checkAlarm);
    super.dispose();
  }

  void _checkAlarm() {
    // Buka layar alarm sekali untuk setiap kejadian alarm baru.
    final s = widget.state;
    if (s.alarmSeq == _seenAlarm || _alarmOpen) return;
    _seenAlarm = s.alarmSeq;
    _alarmOpen = true;
    if (!s.alarmMuted) HapticFeedback.heavyImpact();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AlarmScreen(state: widget.state),
        ),
      );
      _alarmOpen = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) => Scaffold(
        appBar: buildAppBar(s),
        body: IndexedStack(
          index: _tab,
          children: [
            ControlScreen(state: s),
            HistoryScreen(state: s, visible: _tab == 1),
            SettingsScreen(state: s),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune),
              label: 'Kontrol',
            ),
            NavigationDestination(
              icon: Icon(Icons.show_chart_outlined),
              selectedIcon: Icon(Icons.show_chart),
              label: 'Riwayat',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Pengaturan',
            ),
          ],
        ),
      ),
    );
  }
}
