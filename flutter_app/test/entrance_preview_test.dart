import 'package:cart3r/widgets/helicopter_entrance.dart';
import 'package:flutter/material.dart';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('entrance frames', (tester) async {
    final fontData = File(
            '/home/hatch/tools/flutter/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf')
        .readAsBytesSync();
    final loader = FontLoader('Roboto')
      ..addFont(Future.value(ByteData.sublistView(fontData)));
    await loader.load();
    tester.view.physicalSize = const Size(400, 380);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: Color(0xFF050A1F),
          body: Center(child: HelicopterEntrance(height: 340)),
        ),
      ),
    );
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 600)));
    await tester.pump();
    final shots = <String, int>{
      'rotor_a_flyin': 700,
      'rotor_b_flyin': 755,
      'rotor_c_flyin': 810,
      'frame2_landing': 1600,
      'frame3_boy_out': 2100,
      'frame4_walk_box': 2900,
      'frame5_open': 3600,
      'frame6_final': 4100,
    };
    var elapsed = 0;
    for (final e in shots.entries) {
      await tester.pump(Duration(milliseconds: e.value - elapsed));
      elapsed = e.value;
      await expectLater(
        find.byType(HelicopterEntrance),
        matchesGoldenFile('goldens/${e.key}.png'),
      );
    }
  });
}
