// Alat bantu: render setiap layar ke PNG untuk ditinjau.
// Jalankan: flutter test test/screenshots_test.dart --dart-define=SHOT_DIR=/path
@Tags(['screenshots'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:smoking_chamber/main.dart';
import 'package:smoking_chamber/state.dart';

import 'fake_api.dart';

const _dir = String.fromEnvironment('SHOT_DIR');

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await l.load();
}

Future<void> _shot(WidgetTester t, String name) async {
  await t.pumpAndSettle();
  final boundary = t.renderObject<RenderRepaintBoundary>(
    find.byType(RepaintBoundary).first,
  );
  await t.runAsync(() async {
    final img = await boundary.toImage(pixelRatio: 2);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$_dir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  testWidgets('screenshots', (t) async {
    if (_dir.isEmpty) return;
    await t.runAsync(() async {
      await _font('PlusJakartaSans', [
        'assets/fonts/PlusJakartaSans-Regular.ttf',
        'assets/fonts/PlusJakartaSans-SemiBold.ttf',
        'assets/fonts/PlusJakartaSans-Bold.ttf',
      ]);
      await _font('MaterialIcons', [
        '/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ]);
    });
    t.view.physicalSize = const Size(412, 915);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final api = FakeApi();
    final s = ChamberState(api: api);
    await s.poll();

    await t.pumpWidget(RepaintBoundary(child: SmokeMonApp(state: s)));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await _shot(t, '1_splash');

    await t.tap(find.text('Masuk'));
    await t.pumpAndSettle();
    await s.startSession();
    await t.pumpAndSettle();
    await _shot(t, '2_kontrol');

    await t.tap(find.text('Riwayat'));
    await t.pumpAndSettle();
    await _shot(t, '3_riwayat');

    await t.tap(find.text('Pengaturan'));
    await t.pumpAndSettle();
    await _shot(t, '4_pengaturan');

    api.triggerSimulatedOverheat(125.0);
    await s.poll();
    await t.pumpAndSettle();
    await _shot(t, '5_alarm');

    await t.pumpWidget(const SizedBox());
    await t.pump();
    s.dispose();
  });
}
