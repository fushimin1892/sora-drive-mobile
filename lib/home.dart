import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'connect.dart';
import 'gallery_design.dart';
import 'library.dart';
import 'viewer.dart';

class GalleryHome extends StatefulWidget {
  const GalleryHome({super.key});
  @override
  State<GalleryHome> createState() => _GalleryHomeState();
}

class _GalleryHomeState extends State<GalleryHome> {
  final device = DeviceLibrary();
  List<MediaItem> local = [], remote = [];
  Vault? vault;
  int tab = 0, filter = 0;
  bool busy = true;
  String? status;
  List<MediaItem> get collection {
    final items = <String, MediaItem>{
      for (final x in remote) x.id: x,
      for (final x in local) x.id: x,
    }.values;
    final serverIds = remote
        .where((x) => tab != 2 || x.token != null)
        .map((x) => x.id)
        .toSet();
    return items.where((x) => tab == 0 || serverIds.contains(x.id)).toList()
      ..sort((a, b) => b.created.compareTo(a.created));
  }

  @override
  void initState() {
    super.initState();
    initialize();
  }

  void message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> initialize() async {
    try {
      if (Platform.isAndroid) {
        final lost = await ImagePicker().retrieveLostData();
        for (final item in lost.files ?? <XFile>[]) {
          await device.add(item);
        }
      }
      local = await device.list();
      vault = await Vault.load();
      if (vault != null) remote = await vault!.list();
    } catch (e) {
      message('一部のデータを読み込めませんでした。下に引いて再読み込みできます。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
    } catch (e) {
      message(
        e is FormatException ? e.message : '操作を完了できませんでした。保存先とネットワークを確認してください。',
      );
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          status = null;
        });
      }
    }
  }

  Future<void> refresh() async {
    final list = await device.list();
    if (mounted) setState(() => local = list);
    if (vault != null) {
      final files = await vault!.list();
      if (mounted) setState(() => remote = files);
    }
  }

  Future<Vault?> connect({bool force = false}) async {
    if (vault != null && !force) return vault;
    final result = await showModalBottomSheet<Vault>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => ConnectSheet(current: vault),
    );
    if (result != null && mounted) {
      setState(() {
        vault = result;
        remote = [];
      });
      await refresh();
    }
    return result;
  }

  Future<void> importFiles() async {
    final toServer = tab == 1;
    if (toServer && vault == null && await connect() == null) return;
    final picked = await ImagePicker().pickMultipleMedia(
      requestFullMetadata: false,
    );
    if (picked.isEmpty) return;
    final imported = <String>{};
    try {
      for (final (i, file) in picked.indexed) {
        if (mounted) {
          setState(() => status = '取り込み中  ${i + 1} / ${picked.length}');
        }
        imported.add(await device.add(file));
      }
    } finally {
      final list = await device.list();
      if (mounted) {
        setState(() {
          local = list;
          tab = toServer ? 1 : 0;
          filter = 0;
        });
      }
    }
    final server = vault;
    if (server == null || (!server.isCloud && !toServer)) {
      message('端末に保存しました。クラウド保存は右上の保存先設定から接続できます。');
      return;
    }
    try {
      for (final item in local.where((e) => imported.contains(e.id))) {
        await backup(server, item);
      }
      message('クラウドに保存しました。');
    } catch (_) {
      message('端末に保存しました。クラウドに未保存のファイルは「…」からバックアップを再試行できます。');
    }
  }

  Future<void> backup(Vault server, MediaItem item) async {
    if (remote.any((x) => x.id == item.id)) return;
    if (mounted) setState(() => status = 'バックアップ中  ${item.name}');
    await server.backup(item);
    await refresh();
  }

  Future<void> copyLink(Vault server, MediaItem item) async {
    await backup(server, item);
    final token = await server.share(item.id);
    await Clipboard.setData(ClipboardData(text: server.shared(token)));
    await refresh();
    message('共有リンクをコピーしました。');
  }

  Future<void> options(MediaItem item) async {
    final saved = remote.where((x) => x.id == item.id).firstOrNull;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                item.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                '${sizeLabel(item.size)}  ·  ${saved == null ? 'この端末に保存' : 'バックアップ済み'}',
              ),
            ),
            if (saved == null)
              ListTile(
                leading: const Icon(Icons.cloud_upload_outlined),
                title: const Text('バックアップする'),
                onTap: () => Navigator.pop(ctx, 'backup'),
              ),
            ListTile(
              leading: const Icon(Icons.link),
              title: Text(saved?.token == null ? '共有リンクを作成してコピー' : '共有リンクをコピー'),
              onTap: () => Navigator.pop(ctx, 'share'),
            ),
            if (saved?.token != null)
              ListTile(
                leading: const Icon(Icons.link_off),
                title: const Text('リンクの共有を停止'),
                onTap: () => Navigator.pop(ctx, 'revoke'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    await run(() async {
      final server = await connect();
      if (server == null) return;
      if (choice == 'share') {
        await copyLink(server, item);
      } else if (choice == 'backup') {
        await backup(server, item);
        message('バックアップしました。');
      } else {
        await server.revoke(item.id);
        await refresh();
        message('共有を停止しました。');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final all = collection;
    final shown = all
        .where((x) => filter == 0 || (filter == 2) == x.video)
        .toList();
    return Scaffold(
      backgroundColor: paper,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: RefreshIndicator(
              onRefresh: () => run(refresh),
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.filter_hdr_rounded,
                                color: accent,
                                size: 32,
                              ),
                              const SizedBox(width: 7),
                              const Text(
                                'Sora',
                                style: TextStyle(
                                  fontSize: 29,
                                  fontFamily: 'serif',
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -1.4,
                                ),
                              ),
                              const Spacer(),
                              IconButton.filledTonal(
                                tooltip: '保存先の設定',
                                onPressed: busy
                                    ? null
                                    : () => run(() async {
                                        await connect(force: true);
                                      }),
                                icon: const Icon(Icons.tune_rounded, size: 20),
                              ),
                            ],
                          ),
                          const SizedBox(height: 22),
                          SkyCard(
                            items: all,
                            shared: tab == 2,
                            server: tab == 1,
                          ),
                          const SizedBox(height: 26),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Text(
                                ['ライブラリ', 'サーバー', '共有リンク'][tab],
                                style: const TextStyle(
                                  fontSize: 25,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -1,
                                ),
                              ),
                              if (tab != 2)
                                FilledButton.icon(
                                  onPressed: busy
                                      ? null
                                      : () => run(importFiles),
                                  icon: const Icon(Icons.add, size: 18),
                                  label: Text(tab == 1 ? 'アップロード' : '写真・動画を追加'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 7,
                            children: [
                              for (final (i, title) in [
                                'すべて',
                                '写真',
                                '動画',
                              ].indexed)
                                ChoiceChip(
                                  showCheckmark: false,
                                  label: Text(title),
                                  selected: i == filter,
                                  onSelected: (_) => setState(() => filter = i),
                                ),
                            ],
                          ),
                          if (busy) ...[
                            const SizedBox(height: 12),
                            const LinearProgressIndicator(minHeight: 2),
                            if (status != null)
                              Text(
                                status!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                          const SizedBox(height: 14),
                        ],
                      ),
                    ),
                  ),
                  if (shown.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 28,
                          horizontal: 24,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              tab == 2
                                  ? Icons.link
                                  : Icons.photo_library_outlined,
                              color: accent,
                              size: 35,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              busy
                                  ? '読み込み中…'
                                  : tab == 2
                                  ? '共有中の${['ファイル', '写真', '動画'][filter]}はありません'
                                  : tab == 1
                                  ? (vault == null
                                        ? 'サーバーが未接続です'
                                        : '保存済みの${['ファイル', '写真', '動画'][filter]}はありません')
                                  : '${['写真や動画', '写真', '動画'][filter]}がまだありません',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (!busy)
                              Padding(
                                padding: const EdgeInsets.only(top: 7),
                                child: Text(
                                  tab == 2
                                      ? 'ファイルの「その他」からリンクを作成できます。'
                                      : tab == 1
                                      ? '「アップロード」で写真や動画をサーバーに保存できます。'
                                      : '「写真・動画を追加」から選べます。',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Color(0xff626074),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                      sliver: SliverGrid.builder(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 235,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                              childAspectRatio: .89,
                            ),
                        itemCount: shown.length,
                        itemBuilder: (_, i) {
                          final item = shown[i];
                          return Material(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      Viewer(item: item, vault: vault),
                                ),
                              ),
                              child: Column(
                                children: [
                                  Expanded(
                                    child: SizedBox.expand(
                                      child: item.video
                                          ? const ColoredBox(
                                              color: Color(0xff494564),
                                              child: Icon(
                                                Icons.play_circle_outline,
                                                size: 40,
                                                color: Colors.white,
                                              ),
                                            )
                                          : Hero(
                                              tag: item.id,
                                              child: photo(
                                                item,
                                                vault,
                                                width: 480,
                                              ),
                                            ),
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            Text(
                                              sizeLabel(item.size),
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Color(0xff686678),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'その他',
                                        onPressed: busy
                                            ? null
                                            : () => options(item),
                                        icon: const Icon(Icons.more_horiz),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() {
          tab = value;
          filter = 0;
        }),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'ライブラリ',
          ),
          NavigationDestination(
            icon: Icon(Icons.cloud_outlined),
            selectedIcon: Icon(Icons.cloud),
            label: 'サーバー',
          ),
          NavigationDestination(icon: Icon(Icons.link_rounded), label: '共有リンク'),
        ],
      ),
    );
  }
}
