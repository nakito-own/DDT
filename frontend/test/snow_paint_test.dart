import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ddt_frontend/widgets/ddt_snow.dart';
import 'package:ddt_frontend/widgets/login_background.dart';

void main() {
  testWidgets('snow layers paint without throwing', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Stack(
          children: [
            DdtSnowLayer(back: true),
            DdtSnowLayer(back: false),
          ],
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    await tester.pump(const Duration(milliseconds: 32));
  });

  testWidgets('login backdrop settles off the live blur', (tester) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: LoginBackground(appBackdrop: true)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.byType(RawImage), findsOneWidget);
    expect(find.byType(ImageFiltered), findsNothing);
  });
}
