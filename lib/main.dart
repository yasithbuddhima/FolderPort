import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'file_browser.dart';
import 'privacy_policy.dart';
import 'server_setup.dart';
import 'sftp_connection.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  runApp(const SftpFilesApp());
}

class SftpFilesApp extends StatelessWidget {
  const SftpFilesApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'FolderPort',
    debugShowCheckedModeBanner: false,
    theme: filesTheme(),
    home: const _Home(),
  );
}

class _Home extends StatefulWidget {
  const _Home();

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  ServerProfile? _profile;
  OpenFolder? _folder;
  bool _loading = true;
  bool _storageError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _storageError = false;
    });
    try {
      final profile = await ServerProfile.load();
      if (mounted) setState(() => _profile = profile);
    } catch (_) {
      if (mounted) setState(() => _storageError = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setUp() async {
    final folder = await Navigator.of(context).push<OpenFolder>(
      MaterialPageRoute(builder: (_) => ServerSetup(initial: _profile)),
    );
    if (folder == null) return;
    if (!mounted) {
      folder.connection.close();
      return;
    }
    setState(() {
      _folder = folder;
      _profile = folder.connection.profile;
    });
  }

  Future<void> _forget() async {
    await ServerProfile.forget();
    if (!mounted) return;
    setState(() {
      _profile = null;
      _folder = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_storageError) {
      return Scaffold(
        body: Center(
          child: MessagePanel(
            icon: Icons.lock_outline_rounded,
            title: 'Couldn’t read your server settings',
            detail: 'Unlock your device and try again.',
            action: OutlinedButton(onPressed: _load, child: const Text('Retry')),
          ),
        ),
      );
    }
    final profile = _profile;
    if (profile != null) {
      return FileBrowser(
        key: ObjectKey(profile),
        profile: profile,
        initial: _folder,
        onEdit: _setUp,
        onForget: _forget,
      );
    }
    return _Welcome(onContinue: _setUp);
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onContinue});
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 48).clamp(0.0, double.infinity).toDouble(),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.folder_rounded, color: accent, size: 23),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text('FolderPort', style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        TextButton(
                          onPressed: () => showPrivacyPolicy(context),
                          child: const Text('Privacy policy'),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 34),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _FolderArtwork(),
                          const SizedBox(height: 36),
                          Text('Your server files,\non your phone.',
                            style: Theme.of(context).textTheme.displaySmall),
                          const SizedBox(height: 16),
                          const Text(
                            'Connect to your SFTP server once, then open the app to go straight to your files.',
                            style: TextStyle(color: muted, fontSize: 16, height: 1.5),
                          ),
                        ],
                      ),
                    ),
                    FilledButton(
                      onPressed: onContinue,
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('Set up server'),
                          SizedBox(width: 10),
                          Icon(Icons.arrow_forward_rounded, size: 20),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _FolderArtwork extends StatelessWidget {
  const _FolderArtwork();

  @override
  Widget build(BuildContext context) => Container(
    height: 224,
    width: double.infinity,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(28),
      border: Border.all(color: line),
      gradient: const RadialGradient(
        center: Alignment(0.16, -0.15),
        radius: 1.05,
        colors: [Color(0xff292a52), surface],
      ),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        for (final diameter in [116.0, 164.0, 209.0])
          Container(
            width: diameter,
            height: diameter,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xff3a395e)),
            ),
          ),
        Transform.rotate(
          angle: -0.12,
          child: const Icon(Icons.folder_rounded, size: 104, color: accent),
        ),
        Positioned.fill(
          child: Align(
            alignment: const Alignment(0.30, 0.34),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xff282944),
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: const Color(0xff555781)),
              ),
              child: const Icon(Icons.lock_outline_rounded, color: accent, size: 21),
            ),
          ),
        ),
      ],
    ),
  );
}
