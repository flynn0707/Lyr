import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Copies the picked file into the app's private `music/` folder and returns
/// a `file://` URI that stays valid across restarts.
Future<String> persistPickedAudio(PlatformFile file, String id) async {
  final documents = await getApplicationDocumentsDirectory();
  final musicDir = Directory('${documents.path}${Platform.pathSeparator}music');
  await musicDir.create(recursive: true);
  final safeName = id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  final extension = (file.extension ?? 'audio').replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  final destination = File('${musicDir.path}${Platform.pathSeparator}$safeName.$extension');
  final sink = destination.openWrite();
  try {
    await sink.addStream(file.readAsByteStream());
    await sink.flush();
  } finally {
    await sink.close();
  }
  return destination.uri.toString();
}
