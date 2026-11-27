import 'package:flutter/material.dart';

import 'library.dart';

class ConnectSheet extends StatefulWidget {
  const ConnectSheet({super.key, this.current});
  final Vault? current;
  @override
  State<ConnectSheet> createState() => _ConnectSheetState();
}

class _ConnectSheetState extends State<ConnectSheet> {
  late final address = TextEditingController(
    text: widget.current?.origin.toString() ?? Vault.cloudUrl,
  );
  late final keyInput = TextEditingController(text: widget.current?.key);
  bool busy = false;
  String? error;
  @override
  void dispose() {
    address.dispose();
    keyInput.dispose();
    super.dispose();
  }

  Future<void> connect() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final uri = Uri.tryParse(address.text.trim());
      if (uri == null ||
          !['http', 'https'].contains(uri.scheme) ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          !['', '/'].contains(uri.path) ||
          uri.hasQuery ||
          uri.hasFragment) {
        throw const FormatException('サーバーの接続先URLを入力してください。');
      }
      if (keyInput.text.trim().isEmpty) {
        throw const FormatException('接続キーを入力してください。');
      }
      final vault = Vault(uri, keyInput.text.trim());
      await vault.list();
      await vault.save();
      if (mounted) Navigator.pop(context, vault);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is FormatException
              ? e.message
              : 'サーバーに接続できません。接続先とネットワークを確認してください。';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      24,
      8,
      24,
      24 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('保存先を接続', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          const Text('Sora Cloud の接続キーを入力してください。接続すると、追加した写真と動画をクラウドにも保存します。'),
          if (widget.current != null && !widget.current!.isCloud)
            TextButton(
              onPressed: () {
                address.text = Vault.cloudUrl;
                keyInput.clear();
              },
              child: const Text('Sora Cloud に切り替える'),
            ),
          const SizedBox(height: 20),
          TextField(
            controller: address,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: '接続先URL',
              hintText: Vault.cloudUrl,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: keyInput,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(labelText: '接続キー'),
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: busy ? null : connect,
            child: Text(busy ? '接続を確認中…' : '接続する'),
          ),
        ],
      ),
    ),
  );
}
