import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'library.dart';

const ink = Color(0xff24243b);
const accent = Color(0xff544584);
const paper = Color(0xfffaf9fc);

class SkyCard extends StatelessWidget {
  const SkyCard({
    super.key,
    required this.items,
    required this.shared,
    this.server = false,
  });
  final List<MediaItem> items;
  final bool shared;
  final bool server;
  @override
  Widget build(BuildContext context) {
    final bytes = items.fold(0, (n, item) => n + item.size);
    final photos = items.where((e) => !e.video).length;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: SkyPrint())),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      shared
                          ? Icons.link_rounded
                          : server
                          ? Icons.cloud_outlined
                          : Icons.photo_library_outlined,
                      color: Colors.white,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      shared
                          ? '共有中のファイル'
                          : server
                          ? 'サーバーに保存済み'
                          : 'コレクション',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${items.length}',
                        style: const TextStyle(
                          fontSize: 52,
                          height: 1,
                          fontWeight: FontWeight.w500,
                          letterSpacing: -3,
                        ),
                      ),
                      const TextSpan(
                        text: '  件',
                        style: TextStyle(fontSize: 16),
                      ),
                    ],
                  ),
                  style: const TextStyle(color: Colors.white),
                ),
                const SizedBox(height: 12),
                Text(
                  '写真 $photos  ·  動画 ${items.length - photos}  ·  ${sizeLabel(bytes)}',
                  style: const TextStyle(
                    color: Color(0xfff0eafb),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SkyPrint extends CustomPainter {
  const SkyPrint();
  @override
  void paint(Canvas c, Size size) {
    final w = size.width, h = size.height;
    final box = Offset.zero & size;
    c.drawRect(
      box,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [Color(0xff22233c), Color(0xff45436d), Color(0xffab95c5)],
        ).createShader(box),
    );
    final center = Offset(w * .82, h * .37);
    final r = math.min(w * .115, h * .27);
    c.drawCircle(
      center,
      r,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xffffecce), Color(0xffedb9b5), Color(0xffbb98c7)],
        ).createShader(Rect.fromCircle(center: center, radius: r)),
    );
    for (var layer = 0; layer < 5; layer++) {
      final path = Path();
      for (int x = 0; x <= 100; x++) {
        final t = x / 100;
        final y =
            h *
            (.60 +
                layer * .105 +
                .14 * math.sin(t * 5.2 + layer * .60) +
                .08 * math.sin(t * 8.5 - layer * .45) -
                t * .16);
        if (x == 0) {
          path.moveTo(0, y);
        } else {
          path.lineTo(t * w, y);
        }
      }
      path.lineTo(w, h);
      path.lineTo(0, h);
      path.close();
      const right = [
        Color(0xffb7a4cc),
        Color(0xff9486b6),
        Color(0xff786b9e),
        Color(0xff555582),
        Color(0xff404266),
      ];
      c.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            colors: [const Color(0xff2e304f), right[layer]],
          ).createShader(box),
      );
    }
    c.drawRect(
      box,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0x88202338), Color(0x00202338)],
          stops: [0, .62],
        ).createShader(box),
    );
  }

  @override
  bool shouldRepaint(SkyPrint oldDelegate) => false;
}
