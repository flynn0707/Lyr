import 'package:http/http.dart' as http;

import '../../models/update_info.dart';
import 'update_service.dart';

class InstallPermissionException implements Exception {
  const InstallPermissionException();
}

class UpdateInstaller {
  final http.Client _client = http.Client();

  /// In-app updates are an Android-only feature.
  bool get isSupported => false;

  Future<List<String>> deviceAbis() async => const [];

  Future<String> downloadApk(
    UpdateAsset asset, {
    required void Function(double progress) onProgress,
    String versionName = '',
  }) async {
    throw const UpdateException('Updates are delivered automatically on the web.');
  }

  Future<void> installApk(String path) async {
    throw const UpdateException('Installing APKs is only available in the Android app.');
  }

  Future<void> openInstallPermissionSettings() async {}

  void dispose() => _client.close();
}
