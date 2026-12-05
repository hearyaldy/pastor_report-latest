import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'mission_overview_cards_test.dart' show missionOverviewFixture;
void main() {
 testWidgets('Preview scope and matching collection cards', (tester) async {
  await tester.runAsync(() async {
   await (FontLoader('Roboto')..addFont(File('/System/Library/Fonts/Supplemental/Arial.ttf').readAsBytes().then((bytes)=>ByteData.sublistView(bytes)))).load();
   await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final width in [390.0,1280.0]) {
   tester.view.physicalSize=Size(width,1100);tester.view.devicePixelRatio=1;
   final key=GlobalKey();
   await tester.pumpWidget(RepaintBoundary(key:key,child:missionOverviewFixture()));
   await tester.pumpAndSettle();
   expect(tester.takeException(),isNull);
   await tester.runAsync(() async {
    final img=await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
    final bytes=await img.toByteData(format:ui.ImageByteFormat.png);
    await File('/tmp/mission-scope-${width.toInt()}.png').writeAsBytes(bytes!.buffer.asUint8List());
   });
  }
  tester.view.resetPhysicalSize();tester.view.resetDevicePixelRatio();
 });
}
