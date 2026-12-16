import 'dart:io';

import 'package:flutter/material.dart';

import 'sftp_connection.dart';
import 'theme.dart';

class ServerSetup extends StatefulWidget {
  const ServerSetup({super.key, this.initial});
  final ServerProfile? initial;

  @override
  State<ServerSetup> createState() => _ServerSetupState();
}

class _ServerSetupState extends State<ServerSetup> {
  final _form = GlobalKey<FormState>();
  late final _host = TextEditingController(text: widget.initial?.host);
  late final _port = TextEditingController(text: (widget.initial?.port ?? 22).toString());
  late final _username = TextEditingController(text: widget.initial?.username);
  late final _password = TextEditingController(
    text: widget.initial?.useKey == false ? widget.initial?.secret : null,
  );
  late final _key = TextEditingController(
    text: widget.initial?.useKey == true ? widget.initial?.secret : null,
  );
  late final _passphrase = TextEditingController(text: widget.initial?.passphrase);
  late final _path = TextEditingController(
    text: widget.initial?.startPath == '.' ? '' : widget.initial?.startPath,
  );

  late bool _useKey = widget.initial?.useKey ?? false;
  bool _connecting = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in [_host, _port, _username, _password, _key, _passphrase, _path]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<bool> _confirmKey(String address, String fingerprint) async {
    if (!mounted) return false;
    return await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Verify server key'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Compare the fingerprint for $address with the one from your server administrator.'),
            const SizedBox(height: 16),
            SelectableText(fingerprint, style: const TextStyle(fontFamily: 'monospace', color: accent)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Trust key')),
        ],
      ),
    ) ?? false;
  }

  Future<void> _connect() async {
    if (_connecting || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final initial = widget.initial;
    final enteredHost = _host.text.trim();
    final host = enteredHost.startsWith('[') && enteredHost.endsWith(']')
        ? enteredHost.substring(1, enteredHost.length - 1)
        : enteredHost;
    final port = int.parse(_port.text.trim());
    final profile = ServerProfile(
      host: host,
      port: port,
      username: _username.text.trim(),
      secret: _useKey ? _key.text.trim() : _password.text,
      useKey: _useKey,
      passphrase: _useKey ? _passphrase.text : '',
      startPath: _path.text.trim().isEmpty ? '.' : _path.text.trim(),
      fingerprint: initial?.host.toLowerCase() == host.toLowerCase() && initial?.port == port
          ? initial?.fingerprint
          : null,
    );
    setState(() {
      _connecting = true;
      _error = null;
    });

    OpenFolder? folder;
    var saving = false;
    try {
      folder = await OpenFolder.connect(
        profile,
        trust: (key) => _confirmKey(profile.address, key),
      );
      saving = true;
      await folder.connection.profile.save();
      if (!mounted) {
        folder.connection.close();
        return;
      }
      Navigator.of(context).pop(folder);
    } catch (error) {
      folder?.connection.close();
      if (!mounted) return;
      setState(() {
        _connecting = false;
        _error = saving
            ? 'Could not save the connection on this device.'
            : connectionMessage(error, 'Could not connect. Check that SFTP is enabled on this server.');
      });
    }
  }

  String? _required(String? value) => value == null || value.trim().isEmpty
      ? 'Required'
      : null;

  String? _validateHost(String? value) {
    final host = value?.trim() ?? '';
    if (host.isEmpty) return 'Enter a host or IP address';
    if (RegExp(r'[\s/@?#]').hasMatch(host)) return 'Enter a host or IP address';
    if (host.contains(':') || host.contains('[') || host.contains(']')) {
      final address = host.startsWith('[') && host.endsWith(']')
          ? host.substring(1, host.length - 1)
          : host;
      if (!address.contains(':') || InternetAddress.tryParse(address) == null) {
        return 'Enter an IPv6 address or use the port field';
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_connecting,
    child: Scaffold(
      appBar: AppBar(automaticallyImplyLeading: !_connecting),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 518),
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: const Color(0xff262740),
                        borderRadius: BorderRadius.circular(17),
                      ),
                      child: const Icon(Icons.dns_outlined, color: accent),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(widget.initial == null ? 'Set up server' : 'Edit server',
                    style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 8),
                  const Text('Enter the SFTP details for the server you want to browse.',
                    style: TextStyle(color: muted, fontSize: 15)),
                  const SizedBox(height: 27),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _host,
                          enabled: !_connecting,
                          decoration: const InputDecoration(labelText: 'Host', hintText: 'files.example.com'),
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          validator: _validateHost,
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 97,
                        child: TextFormField(
                          controller: _port,
                          enabled: !_connecting,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Port'),
                          validator: (value) {
                            final port = int.tryParse(value?.trim() ?? '');
                            return port == null || port < 1 || port > 65535 ? '1–65535' : null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _username,
                    enabled: !_connecting,
                    autocorrect: false,
                    decoration: const InputDecoration(labelText: 'Username'),
                    validator: _required,
                  ),
                  const SizedBox(height: 22),
                  const Text('Authentication', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 9),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: false, label: Text('Password')),
                      ButtonSegment(value: true, label: Text('SSH key')),
                    ],
                    selected: {_useKey},
                    onSelectionChanged: _connecting
                        ? null
                        : (selection) => setState(() => _useKey = selection.single),
                  ),
                  const SizedBox(height: 14),
                  if (_useKey) ...[
                    TextFormField(
                      key: const ValueKey('private-key'),
                      controller: _key,
                      enabled: !_connecting,
                      minLines: 3,
                      maxLines: 5,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: const InputDecoration(labelText: 'Private key', hintText: 'Paste your private key'),
                      validator: _required,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _passphrase,
                      enabled: !_connecting,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Key passphrase (optional)'),
                    ),
                  ] else
                    TextFormField(
                      key: const ValueKey('password'),
                      controller: _password,
                      enabled: !_connecting,
                      obscureText: !_showPassword,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        suffixIcon: IconButton(
                          tooltip: _showPassword ? 'Hide password' : 'Show password',
                          onPressed: _connecting ? null : () => setState(() => _showPassword = !_showPassword),
                          icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                        ),
                      ),
                      validator: (value) => value == null || value.isEmpty ? 'Required' : null,
                    ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _path,
                    enabled: !_connecting,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Starting folder (optional)',
                      hintText: 'Your server home folder',
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Semantics(
                      liveRegion: true,
                      child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _connecting ? null : _connect,
                    child: _connecting
                        ? const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                              SizedBox(width: 12),
                              Text('Connecting…'),
                            ],
                          )
                        : const Text('Connect'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
