import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'library.dart';

Widget photo(
  MediaItem item,
  Vault? vault, {
  BoxFit fit = BoxFit.cover,
  int? width,
}) {
  Widget error(BuildContext _, Object error, StackTrace? stack) => const Center(
    child: Icon(Icons.broken_image_outlined, color: Colors.grey),
  );
  if (item.file != null) {
    return Image.file(
      item.file!,
      fit: fit,
      cacheWidth: width,
      errorBuilder: error,
    );
  }
  return Image.network(
    vault!.media(item.id).toString(),
    headers: vault.headers,
    fit: fit,
    cacheWidth: width,
    errorBuilder: error,
  );
}

class Viewer extends StatefulWidget {
  const Viewer({super.key, required this.item, required this.vault});
  final MediaItem item;
  final Vault? vault;
  @override
  State<Viewer> createState() => _ViewerState();
}

class _ViewerState extends State<Viewer> {
  VideoPlayerController? controller;
  Object? error;
  @override
  void initState() {
    super.initState();
    final item = widget.item;
    if (item.video) {
      final player = item.file != null
          ? VideoPlayerController.file(item.file!)
          : VideoPlayerController.networkUrl(
              widget.vault!.media(item.id),
              httpHeaders: widget.vault!.headers,
            );
      controller = player;
      player
          .initialize()
          .then((_) {
            if (mounted) setState(() {});
          })
          .catchError((Object e) {
            if (mounted) setState(() => error = e);
          });
    }
  }

  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item, player = controller;
    Widget body;
    if (!item.video) {
      body = InteractiveViewer(
        maxScale: 5,
        child: Hero(
          tag: item.id,
          child: photo(item, widget.vault, fit: BoxFit.contain),
        ),
      );
    } else if (error != null) {
      body = const Text(
        'この動画を再生できませんでした。',
        style: TextStyle(color: Colors.white),
      );
    } else if (player == null || !player.value.isInitialized) {
      body = const CircularProgressIndicator(color: Colors.white);
    } else {
      body = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: AspectRatio(
              aspectRatio: player.value.aspectRatio,
              child: VideoPlayer(player),
            ),
          ),
          VideoProgressIndicator(
            player,
            allowScrubbing: true,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
          ValueListenableBuilder(
            valueListenable: player,
            builder: (_, value, child) => IconButton(
              color: Colors.white,
              tooltip: value.isPlaying ? '一時停止' : '再生',
              icon: Icon(
                value.isPlaying ? Icons.pause_circle : Icons.play_circle,
                size: 42,
              ),
              onPressed: () async {
                if (value.isPlaying) {
                  await player.pause();
                } else {
                  if (value.position >= value.duration) {
                    await player.seekTo(Duration.zero);
                  }
                  await player.play();
                }
              },
            ),
          ),
        ],
      );
    }
    return Scaffold(
      backgroundColor: const Color(0xff171820),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(item.name, style: const TextStyle(fontSize: 16)),
      ),
      body: SafeArea(child: Center(child: body)),
    );
  }
}
