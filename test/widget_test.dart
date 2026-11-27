import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sora_drive/gallery_design.dart';
import 'package:sora_drive/library.dart';

void main() {
  testWidgets('summary displays real count, types and bytes', (tester) async {
    final items = [
      MediaItem('a', '春.jpg', 'image/jpeg', 1024, DateTime(2026)),
      MediaItem('b', '海.mp4', 'video/mp4', 1024, DateTime(2026)),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SkyCard(items: items, shared: false)),
      ),
    );
    expect(find.text('写真 1  ·  動画 1  ·  2 KB'), findsOneWidget);
  });
}
