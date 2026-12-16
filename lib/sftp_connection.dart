import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

class ServerProfile {
  const ServerProfile({
    required this.host,
    required this.port,
    required this.username,
    required this.secret,
    required this.useKey,
    required this.passphrase,
    required this.startPath,
    this.fingerprint,
  });

  final String host;
  final int port;
  final String username;
  final String secret;
  final bool useKey;
  final String passphrase;
  final String startPath;
  final String? fingerprint;

  String get address => port == 22
      ? host
      : '${host.contains(':') ? '[$host]' : host}:$port';

  ServerProfile withFingerprint(String value) => ServerProfile(
    host: host,
    port: port,
    username: username,
    secret: secret,
    useKey: useKey,
    passphrase: passphrase,
    startPath: startPath,
    fingerprint: value,
  );

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _storageKey = 'sftp.server.v1';

  static Future<ServerProfile?> load() async {
    final value = await _storage.read(key: _storageKey);
    if (value == null) return null;
    final record = jsonDecode(value) as Map<String, dynamic>;
    return ServerProfile(
      host: record['host'] as String,
      port: record['port'] as int,
      username: record['username'] as String,
      secret: record['secret'] as String,
      useKey: record['useKey'] as bool,
      passphrase: record['passphrase'] as String,
      startPath: record['startPath'] as String,
      fingerprint: record['fingerprint'] as String,
    );
  }

  Future<void> save() => _storage.write(
    key: _storageKey,
    value: jsonEncode({
      'host': host,
      'port': port,
      'username': username,
      'secret': secret,
      'useKey': useKey,
      'passphrase': passphrase,
      'startPath': startPath,
      'fingerprint': fingerprint!,
    }),
  );

  static Future<void> forget() => _storage.delete(key: _storageKey);
}

class SftpFailure implements Exception {
  const SftpFailure(this.message);
  final String message;
}

String connectionMessage(Object error, String fallback) => switch (error) {
  SftpFailure(:final message) => message,
  TimeoutException() => 'The server took too long to respond. Try again.',
  SocketException() => 'Could not reach the server. Check its address and your network.',
  SSHAuthFailError() => 'The server rejected your sign-in details.',
  _ => fallback,
};

String childPath(String directory, String name) =>
    directory == '/' ? '/$name' : '$directory/$name';

String parentPath(String path) {
  final split = path.lastIndexOf('/');
  return split <= 0 ? '/' : path.substring(0, split);
}

class SftpConnection {
  SftpConnection._(this._ssh, this._sftp, this.profile);

  final SSHClient _ssh;
  final SftpClient _sftp;
  final ServerProfile profile;
  static const _timeout = Duration(seconds: 20);
  static const _transferTimeout = Duration(seconds: 35);

  bool get isClosed => _ssh.isClosed;

  static Future<SftpConnection> connect(
    ServerProfile profile, {
    Future<bool> Function(String fingerprint)? trust,
  }) async {
    List<SSHKeyPair>? keys;
    if (profile.useKey) {
      try {
        keys = SSHKeyPair.fromPem(
          profile.secret,
          profile.passphrase.isEmpty ? null : profile.passphrase,
        );
      } catch (_) {
        throw const SftpFailure('Check the private key format and passphrase.');
      }
    }

    final socket = await SSHSocket.connect(
      profile.host,
      profile.port,
      timeout: _timeout,
    );
    String? fingerprint;
    SftpFailure? verificationError;

    final ssh = SSHClient(
      socket,
      username: profile.username,
      identities: keys,
      onPasswordRequest: profile.useKey ? null : () => profile.secret,
      handshakeTimeout: const Duration(minutes: 3),
      authTimeout: _timeout,
      onVerifyHostKey: (_, bytes) async {
        final offered = utf8.decode(bytes);
        if (profile.fingerprint != null && profile.fingerprint != offered) {
          verificationError = const SftpFailure(
            'The server key changed. Verify the change with your server administrator before forgetting and setting up this server again.',
          );
          return false;
        }
        if (profile.fingerprint == null && (trust == null || !await trust(offered))) {
          verificationError = const SftpFailure('The server key was declined.');
          return false;
        }
        fingerprint = offered;
        return true;
      },
    );
    // Authentication and the transport can report the same error separately.
    unawaited(ssh.done.then<void>((_) {}, onError: (Object _) {}));

    try {
      await ssh.authenticated;
      final sftp = await ssh.sftp().timeout(_timeout);
      await sftp.handshake.timeout(_timeout);
      return SftpConnection._(ssh, sftp, profile.withFingerprint(fingerprint!));
    } catch (error) {
      ssh.close();
      throw verificationError ?? error;
    }
  }

  Future<String> startingDirectory() =>
      _sftp.absolute(profile.startPath).timeout(_timeout);

  Future<List<SftpName>> list(String path) async {
    final entries = await _sftp.listdir(path).timeout(_timeout);
    return entries.where((entry) {
      final name = entry.filename;
      return name.isNotEmpty && name != '.' && name != '..' &&
          !name.contains('/') && !name.contains('\x00');
    }).toList();
  }

  Future<SftpFileAttrs> stat(String path) => _sftp.stat(path).timeout(_timeout);

  Future<File> download(
    String remotePath,
    String name,
    void Function(int received) onProgress,
  ) async {
    final cache = await getTemporaryDirectory();
    final directory = await cache.createTemp('sftp-');
    final file = File('${directory.path}/${name.replaceAll('\\', '_')}');

    try {
      final remote = await _sftp.open(remotePath).timeout(_timeout);
      try {
        final output = await file.open(mode: FileMode.write);
        try {
          await for (final data in remote.read(onProgress: onProgress)
              .timeout(_transferTimeout)) {
            await output.writeFrom(data);
          }
        } finally {
          await output.close();
        }
      } finally {
        await remote.close().timeout(_timeout);
      }
      return file;
    } catch (_) {
      if (await directory.exists()) await directory.delete(recursive: true);
      rethrow;
    }
  }

  void close() => _ssh.close();
}

class OpenFolder {
  const OpenFolder(this.connection, this.path, this.entries);
  final SftpConnection connection;
  final String path;
  final List<SftpName> entries;

  static Future<OpenFolder> connect(
    ServerProfile profile, {
    Future<bool> Function(String fingerprint)? trust,
  }) async {
    final connection = await SftpConnection.connect(profile, trust: trust);
    try {
      final path = await connection.startingDirectory();
      return OpenFolder(connection, path, await connection.list(path));
    } catch (error) {
      connection.close();
      if (error is SftpStatusError) {
        throw const SftpFailure('Could not open the starting folder. Check its path and permissions.');
      }
      rethrow;
    }
  }
}
