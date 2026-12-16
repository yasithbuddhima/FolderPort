import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import 'android_documents.dart';
import 'privacy_policy.dart';
import 'sftp_connection.dart';
import 'theme.dart';

enum _Sort { name, newest }
enum _ServerAction { edit, refresh, hidden, privacy, forget }
enum _FileAction { open, save, share }

class FileBrowser extends StatefulWidget {
  const FileBrowser({
    super.key,
    required this.profile,
    required this.initial,
    required this.onEdit,
    required this.onForget,
  });

  final ServerProfile profile;
  final OpenFolder? initial;
  final Future<void> Function() onEdit;
  final Future<void> Function() onForget;

  @override
  State<FileBrowser> createState() => _FileBrowserState();
}

class _FileBrowserState extends State<FileBrowser> {
  final _search = TextEditingController();
  final _downloads = <String, ({File file, int size, int modified})>{};
  SftpConnection? _connection;
  List<SftpName> _entries = [];
  String? _path;
  String? _startingPath;
  String? _error;
  String? _transferLabel;
  double? _progress;
  bool _busy = false;
  bool _grid = false;
  bool _showHidden = false;
  _Sort _sort = _Sort.name;

  @override
  void initState() {
    super.initState();
    final folder = widget.initial;
    if (folder == null) {
      _load();
    } else {
      _connection = folder.connection;
      _startingPath = _path = folder.path;
      _entries = folder.entries;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _connection?.close();
    super.dispose();
  }

  Future<SftpConnection> _ensureConnection() async {
    final active = _connection;
    if (active != null && !active.isClosed) return active;
    final connection = await SftpConnection.connect(widget.profile);
    if (mounted) {
      _connection = connection;
    } else {
      connection.close();
    }
    return connection;
  }

  Future<void> _load([String? destination]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      if (_path == null) {
        final folder = await OpenFolder.connect(widget.profile);
        if (!mounted) {
          folder.connection.close();
          return;
        }
        _connection = folder.connection;
        _startingPath = _path = folder.path;
        _entries = folder.entries;
      } else {
        final connection = await _ensureConnection();
        if (!mounted) return;
        final target = destination ?? _path!;
        final entries = await connection.list(target);
        if (!mounted) return;
        if (_path != target) _search.clear();
        _path = target;
        _entries = entries;
      }
    } catch (error) {
      if (!mounted) return;
      final message = connectionMessage(error, 'Could not open this folder. Check its permissions or refresh.');
      if (_path == null || destination == null || destination == _path) {
        _error = message;
      } else {
        _showMessage(message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<File> _localFile(
    SftpConnection connection,
    String path,
    String name,
    SftpFileAttrs attrs,
  ) async {
    final size = attrs.size;
    final modified = attrs.modifyTime;
    final cached = _downloads[path];
    if (cached != null && cached.size == size && cached.modified == modified) {
      final local = await cached.file.stat();
      if (local.type == FileSystemEntityType.file && local.size == size) {
        return cached.file;
      }
    }
    _downloads.remove(path);

    if (mounted) _startTransfer('Downloading $name');
    final file = await connection.download(path, name, (received) {
      _updateProgress(received, size);
    });
    if (size != null && modified != null) {
      _downloads[path] = (file: file, size: size, modified: modified);
    }
    if (mounted) setState(() => _transferLabel = null);
    return file;
  }

  Future<void> _actOnEntry(SftpName entry, _FileAction action) async {
    if (_busy || _path == null) return;
    final path = childPath(_path!, entry.filename);
    if (entry.attr.isDirectory) {
      await _load(path);
      return;
    }

    setState(() => _busy = true);
    String? directory;
    try {
      final connection = await _ensureConnection();
      if (!mounted) return;
      final attrs = await connection.stat(path);
      if (!mounted) return;
      if (attrs.isDirectory) {
        directory = path;
      } else {
        if (!attrs.isFile && attrs.type != null) {
          throw const SftpFailure('This entry cannot be opened as a file.');
        }
        final file = await _localFile(connection, path, entry.filename, attrs);
        if (!mounted) return;

        switch (action) {
          case _FileAction.open:
            final result = await OpenFilex.open(file.path);
            if (mounted && result.type != ResultType.done) {
              _showMessage('No viewer could open this file. You can save a copy from its menu.');
            }
          case _FileAction.save:
            final saved = await saveLocalCopy(file);
            if (mounted && saved) _showMessage('Saved a copy of “${entry.filename}”.');
          case _FileAction.share:
            final box = context.findRenderObject() as RenderBox;
            await SharePlus.instance.share(ShareParams(
              files: [XFile(file.path)],
              sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
            ));
        }
      }
    } catch (error) {
      if (mounted) {
        final fallback = switch (action) {
          _FileAction.open => 'Could not open this file. Try again.',
          _FileAction.save => 'Could not save this file. Try again.',
          _FileAction.share => 'Could not share this file. Try again.',
        };
        _showMessage(error is PlatformException && error.message != null
            ? error.message!
            : connectionMessage(error, fallback));
      }
    } finally {
      if (mounted) _finishTransfer();
    }
    if (mounted && directory != null) await _load(directory);
  }

  void _startTransfer(String label) => setState(() {
    _transferLabel = label;
    _progress = null;
  });

  void _updateProgress(int bytes, int? size) {
    if (!mounted || size == null || size <= 0) return;
    final progress = (bytes / size).clamp(0.0, 1.0).toDouble();
    if (_progress == null || progress - _progress! >= 0.01) {
      setState(() => _progress = progress);
    }
  }

  void _finishTransfer() => setState(() {
    _busy = false;
    _transferLabel = null;
  });

  Future<void> _uploadFiles() async {
    final directory = _path;
    if (_busy || directory == null) return;
    setState(() => _busy = true);

    UploadBatch? batch;
    var uploaded = 0;
    final failures = <String>[];
    try {
      batch = await UploadBatch.pick();
      if (!mounted || batch == null) return;
      for (final item in batch.files) {
        if (!mounted) return;
        _startTransfer('Uploading ${item.name}');
        try {
          final connection = await _ensureConnection();
          if (!mounted) return;
          final size = await item.file.length();
          await connection.upload(directory, item.name, item.file, (sent) {
            _updateProgress(sent, size);
          });
          uploaded++;
        } catch (error) {
          failures.add(connectionMessage(error, 'Could not upload “${item.name}”. Check your write access.'));
        }
      }
    } on PlatformException catch (error) {
      if (mounted) _showMessage(error.message ?? 'Could not select files.');
      return;
    } finally {
      await batch?.dispose();
      if (mounted) _finishTransfer();
    }

    if (!mounted) return;
    if (uploaded > 0) await _load(directory);
    if (!mounted) return;

    final count = uploaded == 1 ? '1 file uploaded.' : '$uploaded files uploaded.';
    if (failures.isEmpty) {
      _showMessage(count);
    } else if (batch!.files.length == 1) {
      _showMessage(failures.single);
    } else {
      _showMessage('$count ${failures.length} could not be uploaded. ${failures.first}');
    }
  }

  Future<void> _serverAction(_ServerAction action) async {
    switch (action) {
      case _ServerAction.edit:
        await widget.onEdit();
      case _ServerAction.refresh:
        await _load();
      case _ServerAction.hidden:
        setState(() => _showHidden = !_showHidden);
      case _ServerAction.privacy:
        showPrivacyPolicy(context);
      case _ServerAction.forget:
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Forget this server?'),
            content: const Text('This removes its saved connection from this device.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Forget')),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
        setState(() => _busy = true);
        try {
          await widget.onForget();
        } catch (_) {
          if (mounted) _showMessage('Could not remove the saved connection.');
        } finally {
          if (mounted) setState(() => _busy = false);
        }
    }
  }

  List<SftpName> get _visibleEntries {
    final query = _search.text.trim().toLowerCase();
    return _entries.where((entry) {
      return (_showHidden || !entry.filename.startsWith('.')) &&
          entry.filename.toLowerCase().contains(query);
    }).toList()..sort((a, b) {
      if (a.attr.isDirectory != b.attr.isDirectory) return a.attr.isDirectory ? -1 : 1;
      if (_sort == _Sort.newest) {
        final date = (b.attr.modifyTime ?? 0).compareTo(a.attr.modifyTime ?? 0);
        if (date != 0) return date;
      }
      return a.filename.toLowerCase().compareTo(b.filename.toLowerCase());
    });
  }

  bool get _canGoUp => _path != null && _path != '/' && _path != _startingPath;

  @override
  Widget build(BuildContext context) {
    final entries = _visibleEntries;
    return PopScope(
      canPop: !_canGoUp && !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _canGoUp && !_busy) _load(parentPath(_path!));
      },
      child: Scaffold(
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 840),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 18, 14, 16),
                    child: Row(
                      children: [
                        if (_canGoUp)
                          IconButton(
                            tooltip: 'Parent folder',
                            onPressed: _busy ? null : () => _load(parentPath(_path!)),
                            icon: const Icon(Icons.arrow_back_rounded),
                          )
                        else
                          const Padding(
                            padding: EdgeInsets.only(right: 12),
                            child: Icon(Icons.folder_rounded, color: accent, size: 30),
                          ),
                        Expanded(child: Text('Files', style: Theme.of(context).textTheme.headlineMedium)),
                        PopupMenuButton<_ServerAction>(
                          tooltip: 'Server options',
                          enabled: !_busy,
                          icon: const Icon(Icons.more_horiz_rounded),
                          onSelected: _serverAction,
                          itemBuilder: (_) => [
                            const PopupMenuItem(value: _ServerAction.refresh, child: Text('Refresh')),
                            PopupMenuItem(value: _ServerAction.hidden,
                              child: Text(_showHidden ? 'Hide hidden files' : 'Show hidden files')),
                            const PopupMenuItem(value: _ServerAction.edit, child: Text('Edit server')),
                            const PopupMenuItem(value: _ServerAction.privacy, child: Text('Privacy policy')),
                            const PopupMenuItem(value: _ServerAction.forget, child: Text('Forget server')),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: _location(),
                  ),
                  if (_path != null) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 14, 22, 4),
                      child: TextField(
                        controller: _search,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Search this folder',
                          prefixIcon: const Icon(Icons.search_rounded, color: muted),
                          suffixIcon: _search.text.isEmpty ? null : IconButton(
                            tooltip: 'Clear search',
                            onPressed: () => setState(_search.clear),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(23, 4, 16, 2),
                      child: Row(
                        children: [
                          Expanded(child: Text(
                            '${entries.length} ${entries.length == 1 ? 'item' : 'items'}',
                            style: const TextStyle(color: muted),
                          )),
                          TextButton.icon(
                            onPressed: _busy ? null : _uploadFiles,
                            icon: const Icon(Icons.file_upload_outlined, size: 20),
                            label: const Text('Upload'),
                          ),
                          PopupMenuButton<_Sort>(
                            tooltip: 'Sort files',
                            initialValue: _sort,
                            icon: const Icon(Icons.sort_rounded),
                            onSelected: (value) => setState(() => _sort = value),
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: _Sort.name, child: Text('Name')),
                              PopupMenuItem(value: _Sort.newest, child: Text('Newest first')),
                            ],
                          ),
                          IconButton(
                            tooltip: _grid ? 'List view' : 'Grid view',
                            onPressed: () => setState(() => _grid = !_grid),
                            icon: Icon(_grid ? Icons.view_list_outlined : Icons.grid_view_rounded),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_transferLabel != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(22, 3, 22, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_transferLabel!, maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(value: _progress),
                        ],
                      ),
                    )
                  else if (_busy && _path != null)
                    const LinearProgressIndicator()
                  else
                    const Divider(height: 4, indent: 22, endIndent: 22),
                  Expanded(child: _contents(entries)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _location() {
    final path = _path;
    final parts = path?.split('/').where((part) => part.isNotEmpty).toList() ?? <String>[];
    return Container(
      decoration: BoxDecoration(
        color: surface,
        border: Border.all(color: line),
        borderRadius: BorderRadius.circular(17),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: const Color(0xff292a43),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(Icons.dns_outlined, size: 18, color: accent),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.profile.address, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
                if (path == null)
                  Text(_busy ? 'Connecting…' : 'SFTP', style: const TextStyle(color: muted))
                else
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      reverse: true,
                      child: Row(
                        children: [
                          _crumb('Root', '/'),
                          for (var index = 0; index < parts.length; index++) ...[
                            const Icon(Icons.chevron_right_rounded, size: 14, color: muted),
                            _crumb(parts[index], '/${parts.take(index + 1).join('/')}'),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _crumb(String label, String destination) => InkWell(
    onTap: _busy || _path == destination ? null : () => _load(destination),
    borderRadius: BorderRadius.circular(4),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 3),
      child: Text(label, style: TextStyle(
        color: destination == _path ? accent : muted, fontSize: 12,
      )),
    ),
  );

  Widget _contents(List<SftpName> entries) {
    if (_error != null) {
      return Center(child: SingleChildScrollView(child: MessagePanel(
        icon: Icons.cloud_off_outlined,
        title: 'Couldn’t load files',
        detail: _error,
        action: OutlinedButton(onPressed: _load, child: const Text('Retry')),
      )));
    }
    if (_path == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (entries.isEmpty) {
      final searching = _search.text.trim().isNotEmpty;
      final hiddenOnly = !searching && _entries.isNotEmpty && !_showHidden;
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 40),
          children: [
            Center(child: MessagePanel(
              icon: searching ? Icons.search_off_rounded : Icons.folder_open_outlined,
              title: searching ? 'No results' : (hiddenOnly ? 'Only hidden files' : 'This folder is empty'),
              action: hiddenOnly
                  ? OutlinedButton(
                      onPressed: () => setState(() => _showHidden = true),
                      child: const Text('Show hidden files'),
                    )
                  : null,
            )),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: _grid
          ? GridView.builder(
              key: PageStorageKey('grid:$_path'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 240,
                mainAxisExtent: 133,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
              ),
              itemCount: entries.length,
              itemBuilder: (_, index) => _entry(entries[index], grid: true),
            )
          : ListView.separated(
              key: PageStorageKey('list:$_path'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(17, 6, 17, 24),
              itemCount: entries.length,
              separatorBuilder: (_, _) => const Divider(height: 1, indent: 61, endIndent: 5),
              itemBuilder: (_, index) => _entry(entries[index]),
            ),
    );
  }

  Widget _entry(SftpName entry, {bool grid = false}) {
    final folder = entry.attr.isDirectory;
    final name = entry.filename;
    final details = folder ? 'Folder' : _fileSize(entry.attr.size);
    final action = _busy ? null : () => _actOnEntry(entry, _FileAction.open);
    final appearance = _fileAppearance(entry);
    final icon = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: appearance.$2.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(appearance.$1, color: appearance.$2, size: 23),
    );
    final menu = folder ? null : PopupMenuButton<_FileAction>(
      tooltip: 'File options',
      enabled: !_busy,
      onSelected: (action) => _actOnEntry(entry, action),
      itemBuilder: (_) => const [
        PopupMenuItem(value: _FileAction.open, child: Text('Open')),
        PopupMenuItem(value: _FileAction.save, child: Text('Save a copy')),
        PopupMenuItem(value: _FileAction.share, child: Text('Share')),
      ],
    );
    if (!grid) {
      return ListTile(
        contentPadding: const EdgeInsets.only(left: 5, right: 2),
        minTileHeight: 66,
        leading: icon,
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(details, style: const TextStyle(color: muted, fontSize: 12)),
        trailing: menu ?? const Icon(Icons.chevron_right_rounded, color: muted),
        onTap: action,
      );
    }
    return Material(
      color: surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17),
        side: const BorderSide(color: line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(17),
        onTap: action,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [icon, const Spacer(), if (menu != null) menu]),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              const SizedBox(height: 4),
              Text(details, style: const TextStyle(color: muted, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

String _fileSize(int? size) {
  if (size == null) return 'File';
  if (size < 1024) return '$size B';
  var scaled = size / 1024;
  for (final unit in ['KB', 'MB', 'GB', 'TB']) {
    if (scaled < 1024 || unit == 'TB') {
      return '${scaled.toStringAsFixed(scaled < 10 ? 1 : 0)} $unit';
    }
    scaled /= 1024;
  }
  return '$size B';
}

(IconData, Color) _fileAppearance(SftpName entry) {
  if (entry.attr.isDirectory) return (Icons.folder_rounded, accent);
  if (entry.attr.isSymbolicLink) return (Icons.link_rounded, accent);
  return switch (entry.filename.split('.').last.toLowerCase()) {
    'png' || 'jpg' || 'jpeg' || 'webp' || 'gif' || 'heic' =>
      (Icons.image_outlined, const Color(0xff9fe1cb)),
    'pdf' => (Icons.picture_as_pdf_outlined, const Color(0xffffa7aa)),
    'zip' || 'gz' || 'tar' || '7z' || 'rar' =>
      (Icons.inventory_2_outlined, const Color(0xfff1c78c)),
    'mp4' || 'mkv' || 'mov' || 'webm' =>
      (Icons.movie_outlined, const Color(0xffa8c9ff)),
    'mp3' || 'wav' || 'flac' || 'm4a' =>
      (Icons.audio_file_outlined, const Color(0xffe2b2fb)),
    _ => (Icons.insert_drive_file_outlined, muted),
  };
}
