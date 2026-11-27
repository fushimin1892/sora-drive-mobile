import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';
import 'package:path_provider/path_provider.dart';

class MediaItem {
  const MediaItem(
    this.id,
    this.name,
    this.mime,
    this.size,
    this.created, {
    this.file,
    this.token,
  });
  final String id, name, mime;
  final int size;
  final DateTime created;
  final File? file;
  final String? token;
  bool get video => mime.startsWith('video/');
  factory MediaItem.read(Map<String, dynamic> data, [File? file]) => MediaItem(
    data['id'],
    data['name'],
    data['mime'],
    data['size'],
    DateTime.parse(data['created']),
    file: file,
    token: data['token'],
  );
  Map<String, dynamic> get metadata => {
    'id': id,
    'name': name,
    'mime': mime,
    'size': size,
    'created': created.toUtc().toIso8601String(),
  };
}

class DeviceLibrary {
  Future<Directory> get root async =>
      Directory('${(await getApplicationDocumentsDirectory()).path}/sora')
          .create(recursive: true);
  Future<List<MediaItem>> list() async {
    final result = <MediaItem>[];
    await for (final entry in (await root).list()) {
      if (entry is! Directory ||
          !RegExp(
            r'^[a-f0-9]{64}$',
          ).hasMatch(entry.uri.pathSegments.where((s) => s.isNotEmpty).last)) {
        continue;
      }
      final metadata = jsonDecode(
        await File('${entry.path}/info.json').readAsString(),
      );
      result.add(MediaItem.read(metadata, File('${entry.path}/original')));
    }
    return result..sort((a, b) => b.created.compareTo(a.created));
  }

  Future<String> add(XFile source) async {
    final folder = await root;
    final staging = await folder.createTemp('.import-');
    try {
      final copy = File('${staging.path}/original');
      await source.saveTo(copy.path);
      final id = (await sha256.bind(copy.openRead()).first).toString();
      if (await Directory('${folder.path}/$id').exists()) return id;
      final mime =
          source.mimeType ??
          lookupMimeType(source.name) ??
          lookupMimeType(source.path);
      if (mime == null ||
          !(mime.startsWith('image/') || mime.startsWith('video/'))) {
        throw const FormatException('写真または動画の形式を確認してください。');
      }
      final item = MediaItem(
        id,
        source.name,
        mime,
        await copy.length(),
        DateTime.now(),
      );
      await File('${staging.path}/info.json')
          .writeAsString(jsonEncode(item.metadata), flush: true);
      await staging.rename('${folder.path}/$id');
      return id;
    } finally {
      if (await staging.exists()) await staging.delete(recursive: true);
    }
  }
}

class Vault {
  static const cloudUrl =
      'https://sora-media-library.workspace-812994.chatgpt.site';
  bool get isCloud => origin.origin == cloudUrl;
  Vault(this.origin, this.key);
  final Uri origin;
  final String key;
  static const storage = FlutterSecureStorage();
  static Future<Vault?> load() async {
    final saved = await storage.read(key: 'vault');
    if (saved == null) return null;
    final data = jsonDecode(saved);
    return Vault(Uri.parse(data['origin']), data['key']);
  }

  Future<void> save() => storage.write(
    key: 'vault',
    value: jsonEncode({'origin': origin.toString(), 'key': key}),
  );
  Map<String, String> get headers =>
      isCloud ? {'X-Sora-Key': key} : {'Authorization': 'Bearer $key'};
  Uri media(String id) => origin.resolve('/media/$id');
  String shared(String token) => origin.resolve('/s/$token').toString();

  Future<dynamic> request(
    String method,
    Uri uri, {
    MediaItem? upload,
    int start = 0,
    int? end,
    Map<String, dynamic>? jsonBody,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client.openUrl(method, uri);
      req.followRedirects = false;
      headers.forEach(req.headers.set);
      if (upload != null) {
        req.headers.contentType = ContentType.parse(upload.mime);
        req.contentLength = (end ?? upload.size) - start;
        await req.addStream(
          upload.file!.openRead(start, end).timeout(const Duration(minutes: 2)),
        );
      } else if (jsonBody != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(jsonBody)));
      }
      final response = await req.close().timeout(
        jsonBody != null
            ? const Duration(minutes: 10)
            : const Duration(seconds: 60),
      );
      final raw = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        String message = '保存サーバーでエラーが発生しました（${response.statusCode}）。';
        try {
          message = jsonDecode(raw)['error'] ?? message;
        } on FormatException {
          /* Server may return plain text. */
        }
        throw FormatException(message);
      }
      return jsonDecode(raw);
    } finally {
      client.close(force: true);
    }
  }

  Future<List<MediaItem>> list() async =>
      (await request('GET', origin.resolve('/media')) as List)
          .map((r) => MediaItem.read(r))
          .toList();
  Future<void> backup(MediaItem item) async {
    const chunk = 8 * 1024 * 1024;
    if (item.size > 2 * 1024 * 1024 * 1024) {
      throw const FormatException('1ファイルの上限は2 GiBです。');
    }
    if (!isCloud || item.size <= chunk) {
      await request(
        'PUT',
        media(item.id).replace(queryParameters: {'name': item.name}),
        upload: item,
      );
      return;
    }
    final endpoint = origin.resolve('/media/${item.id}/parts');
    final session = Map<String, String>.from(await request('POST', endpoint));
    final parts = <dynamic>[];
    try {
      for (int start = 0; start < item.size; start += chunk) {
        final address = endpoint.replace(
          queryParameters: {...session, 'part': '${parts.length + 1}'},
        );
        final part = await request(
          'PUT',
          address,
          upload: item,
          start: start,
          end: (start + chunk).clamp(0, item.size),
        );
        parts.add(part);
      }
      await request(
        'POST',
        endpoint.replace(queryParameters: session),
        jsonBody: {...item.metadata, 'parts': parts},
      );
    } catch (_) {
      try {
        await request('DELETE', endpoint.replace(queryParameters: session));
      } catch (_) {
        /* The completed session may already be closed. */
      }
      rethrow;
    }
  }

  Future<String> share(String id) async =>
      (await request('POST', origin.resolve('/media/$id/share')))['token'];
  Future<void> revoke(String id) async =>
      await request('DELETE', origin.resolve('/media/$id/share'));
}

String sizeLabel(int bytes) {
  if (bytes >= 1 << 30) return '${(bytes / (1 << 30)).toStringAsFixed(1)} GB';
  if (bytes >= 1 << 20) return '${(bytes / (1 << 20)).toStringAsFixed(1)} MB';
  if (bytes >= 1 << 10) return '${(bytes / (1 << 10)).toStringAsFixed(0)} KB';
  return '$bytes B';
}
