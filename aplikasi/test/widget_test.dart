import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_api.dart';

import 'package:smoking_chamber/api.dart';
import 'package:smoking_chamber/main.dart';
import 'package:smoking_chamber/state.dart';

void main() {
  test(
    'polling status, START/STOP, kecepatan VFD, dan kalibrasi suhu',
    () async {
      final api = FakeApi();
      final s = ChamberState(api: api);
      await s.poll();

      expect(s.server, ServerStatus.online);
      expect(s.machineState, MachineState.idle);
      expect(s.tempActual, 32.5);
      expect(s.outputs.vfdRelay, isFalse);

      expect(await s.startSession(), isNull);
      expect(s.isRunning, isTrue);
      expect(s.outputs.vfdRelay, isTrue);
      expect(s.outputs.fansRelay, isTrue);
      expect(s.vfdPwmActiveDuty, 2.1); // 42% dari 5% maks PWM

      s.setVfdSpeed(80, immediate: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(api.vfdSpeedPercent, 80.0);
      expect(s.vfdPwmActiveDuty, 4.0);

      expect(await s.calibrateToActualTemp(30.0), isNull);
      expect(s.tempOffsetC, -2.5);
      expect(s.tempActual, 30.0);

      expect(await s.stopSession(), isNull);
      expect(s.isIdle, isTrue);
      expect(s.outputs.vfdRelay, isFalse);
      s.dispose();
    },
  );

  test('E-STOP memblokir reset saat tombol fisik masih tertekan', () async {
    final api = FakeApi();
    final s = ChamberState(api: api);
    await s.poll();

    expect(await s.triggerEstop(), isNull);
    expect(s.isEstop, isTrue);
    expect(s.alarmActive, isTrue);

    api.physicalEstopEngaged = true;
    await s.poll();
    final blocked = await s.resetEstop();
    expect(blocked, isNotNull);
    expect(s.isEstop, isTrue);

    api.physicalEstopEngaged = false;
    expect(await s.resetEstop(), isNull);
    expect(s.isIdle, isTrue);
    expect(s.alarmActive, isFalse);
    s.dispose();
  });

  test(
    'pengaturan tersimpan ke SQLite Orange Pi & URL server bisa diubah',
    () async {
      final api = FakeApi();
      final s = ChamberState(api: api);
      await s.poll();

      s.changeMaxTemp(-20); // 100°C
      s.changeVfdMaxPwm(1); // 6%
      s.changeMistDelayMin(-2); // 8 mnt
      s.changeSprayDurationSec(1.0); // 2.0 dtk
      s.setSpeedStep(10);
      expect(s.settingsDirty, isTrue);

      expect(await s.saveSettings(), isNull);
      expect(s.settingsDirty, isFalse);
      expect(api.settings.maxTemp, 100.0);
      expect(api.settings.vfdMaxPwmDuty, 6.0);
      expect(api.settings.mistDelayMin, 8.0);
      expect(api.settings.sprayDurationSec, 2.0);
      expect(api.settings.speedStep, 10);

      expect(await s.setServerUrl('kosabangsa.crashyet.tech'), isNull);
      expect(api.baseUrl, 'https://kosabangsa.crashyet.tech');
      expect(await s.setServerUrl('192.168.1.99:5000'), isNull);
      expect(api.baseUrl, 'http://192.168.1.99:5000');
      s.dispose();
    },
  );

  testWidgets(
    'alur layar: splash, kontrol, riwayat, pengaturan, alarm overheat',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final api = FakeApi();
      final state = ChamberState(api: api);
      await state.poll();

      await tester.pumpWidget(SmokeMonApp(state: state));
      expect(find.bySemanticsLabel(RegExp('SmokeMon')), findsWidgets);

      await tester.tap(find.text('Masuk'));
      await tester.pumpAndSettle();
      expect(find.text('START'), findsOneWidget);
      expect(find.text('E-STOP DARURAT'), findsOneWidget);

      await tester.tap(find.text('START'));
      await tester.pumpAndSettle();
      expect(state.isRunning, isTrue);

      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();
      expect(find.text('Suhu Chamber (°C)'), findsOneWidget);
      expect(find.text('46,5°C'), findsOneWidget);
      expect(find.text('00:10:00'), findsOneWidget);
      expect(find.text('Sesi dimulai (IDLE -> RUNNING)'), findsOneWidget);

      await tester.tap(find.text('Pengaturan'));
      await tester.pumpAndSettle();
      expect(find.text('Koneksi Orange Pi One'), findsOneWidget);
      expect(find.text('Misting Asap Cair'), findsOneWidget);
      expect(find.text('Tersimpan di Orange Pi'), findsOneWidget);

      // Ubah batas suhu lalu simpan
      state.changeMaxTemp(-10);
      await tester.pump();
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Pengaturan tersimpan di Orange Pi'), findsOneWidget);
      expect(api.settings.maxTemp, 110.0);

      // Simulasikan alarm overheat dari Orange Pi -> layar alarm otomatis terbuka
      api.triggerSimulatedOverheat(125.0);
      await state.poll();
      await tester.pumpAndSettle();
      expect(find.text('Suhu melebihi batas aman'), findsOneWidget);

      await tester.tap(find.text('Matikan unit sekarang'));
      await tester.pumpAndSettle();
      expect(find.text('Unit sudah dimatikan'), findsOneWidget);
      expect(state.isIdle, isTrue);
      expect(api.alarmActions, contains('1:stop'));

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      state.dispose();
    },
  );
}
