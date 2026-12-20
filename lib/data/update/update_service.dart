import 'dart:async';
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;

import '../../config/app_config.dart';
import '../../models/update_info.dart';

class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Verifies an Ed25519 signature over the exact manifest bytes.
Future<bool> verifyManifestSignature({
  required List<int> manifestBytes,
  required List<int> signatureBytes,
  required String publicKeyBase64,
}) async {
  try {
    final publicKeyBytes = base64Decode(publicKeyBase64.trim());
    if (publicKeyBytes.length != 32 || signatureBytes.length != 64) return false;
    final algorithm = Ed25519();
    final publicKey = SimplePublicKey(publicKeyBytes, type: KeyPairType.ed25519);
    return await algorithm.verify(
      manifestBytes,
      signature: Signature(signatureBytes, publicKey: publicKey),
    );
  } catch (_) {
    return false;
  }
}

/// URL of the detached Ed25519 signature published beside a manifest:
/// `.../update-manifest.json` becomes `.../update-manifest.sig`.
String signatureUrlFor(String manifestUrl) {
  final uri = Uri.parse(manifestUrl);
  const manifestSuffix = '.json';
  final path = uri.path.endsWith(manifestSuffix)
      ? '${uri.path.substring(0, uri.path.length - manifestSuffix.length)}.sig'
      : '${uri.path}.sig';
  return uri.replace(path: path).toString();
}

/// Downloads `update-manifest.json` together with its detached
/// `update-manifest.sig`, checks the signature, and only then trusts the
/// contents. Never relies on the GitHub API, so there are no rate limits.
class UpdateService {
  UpdateService({
    http.Client? client,
    String manifestUrl = AppConfig.updateManifestUrl,
    String publicKeyBase64 = AppConfig.updatePublicKey,
  })  : _client = client ?? http.Client(),
        _manifestUrl = manifestUrl,
        _publicKeyBase64 = publicKeyBase64;

  final http.Client _client;
  final String _manifestUrl;
  final String _publicKeyBase64;

  Future<UpdateInfo> fetchLatest() async {
    final manifestResponse = await _get(_manifestUrl, 'application/json');
    if (manifestResponse.statusCode == 404) {
      throw const UpdateException('No update has been published yet.');
    }
    if (manifestResponse.statusCode != 200) {
      throw UpdateException('The update server returned ${manifestResponse.statusCode}.');
    }
    final signatureResponse = await _get(signatureUrlFor(_manifestUrl), 'text/plain');
    if (signatureResponse.statusCode == 404) {
      throw const UpdateException('The published update is not signed, so it was ignored.');
    }
    if (signatureResponse.statusCode != 200) {
      throw UpdateException('The update server returned ${signatureResponse.statusCode}.');
    }

    final List<int> signatureBytes;
    try {
      signatureBytes = base64Decode(utf8.decode(signatureResponse.bodyBytes).trim());
    } catch (_) {
      throw const UpdateException('The update signature is malformed.');
    }
    final valid = await verifyManifestSignature(
      manifestBytes: manifestResponse.bodyBytes,
      signatureBytes: signatureBytes,
      publicKeyBase64: _publicKeyBase64,
    );
    if (!valid) {
      throw const UpdateException('The update failed its security check and was ignored.');
    }

    try {
      final decoded = jsonDecode(utf8.decode(manifestResponse.bodyBytes));
      if (decoded is! Map) throw const FormatException('Manifest is not an object');
      return UpdateInfo.fromJson(Map<String, dynamic>.from(decoded));
    } on FormatException catch (error) {
      throw UpdateException('The update manifest is not valid: ${error.message}');
    }
  }

  Future<http.Response> _get(String url, String accept) async {
    try {
      return await _client.get(
        Uri.parse(url),
        headers: {'Accept': accept, 'Cache-Control': 'no-cache'},
      ).timeout(AppConfig.requestTimeout);
    } on TimeoutException {
      throw const UpdateException('The update server took too long to respond.');
    } catch (_) {
      throw const UpdateException('Could not reach the update server. Check your connection.');
    }
  }

  void dispose() => _client.close();
}
