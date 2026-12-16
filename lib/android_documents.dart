import 'dart:io';

import 'package:flutter/services.dart';

const _documents = MethodChannel('dev.yasithbuddhima.folderport/documents');

Future<bool> saveLocalCopy(File file) async =>
    await _documents.invokeMethod<bool>('saveCopy', {'path': file.path}) ?? false;

class UploadBatch {
  const UploadBatch._(this.directory, this.files);

  final Directory directory;
  final List<({String name, File file})> files;

  static Future<UploadBatch?> pick() async {
    final selection = await _documents.invokeMapMethod<String, Object?>('pickUploads');
    if (selection == null) return null;
    final directory = Directory(selection['directory']! as String);
    final files = (selection['files']! as List<Object?>).cast<Map<Object?, Object?>>();
    return UploadBatch._(directory, [
      for (final file in files)
        (name: file['name']! as String, file: File(file['path']! as String)),
    ]);
  }

  Future<void> dispose() async {
    try {
      await directory.delete(recursive: true);
    } on FileSystemException {
      // Android can clear temporary files while the app is running.
    }
  }
}
