// Checks that dist/update-manifest.json carries a valid Ed25519 signature for
// the public key embedded in the app. Useful for debugging a failed in-app
// update before publishing.
//
//   dart run tool/verify_manifest.dart [dist dir] [--public-key <base64>]

import 'dart:convert';
import 'dart:io';

import 'package:lyr/config/app_config.dart';
import 'package:lyr/data/update/update_service.dart';
import 'package:lyr/models/update_info.dart';

Future<void> main(List<String> args) async {
  var publicKey = AppConfig.updatePublicKey;
  var directory = 'dist';
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--public-key' && i + 1 < args.length) {
      publicKey = args[++i];
    } else if (!args[i].startsWith('--')) {
      directory = args[i];
    }
  }

  final manifestFile = File('$directory/update-manifest.json');
  final signatureFile = File('$directory/update-manifest.sig');
  if (!manifestFile.existsSync() || !signatureFile.existsSync()) {
    stderr.writeln('Missing $directory/update-manifest.json or update-manifest.sig');
    exitCode = 2;
    return;
  }

  final manifestBytes = manifestFile.readAsBytesSync();
  final List<int> signatureBytes;
  try {
    signatureBytes = base64Decode(signatureFile.readAsStringSync().trim());
  } catch (_) {
    stderr.writeln('Signature file is not valid base64.');
    exitCode = 1;
    return;
  }

  final valid = await verifyManifestSignature(
    manifestBytes: manifestBytes,
    signatureBytes: signatureBytes,
    publicKeyBase64: publicKey,
  );
  if (!valid) {
    stderr.writeln('INVALID signature for ${manifestFile.path}');
    stderr.writeln('Public key used: $publicKey');
    exitCode = 1;
    return;
  }

  final info = UpdateInfo.fromJson(
    Map<String, dynamic>.from(jsonDecode(utf8.decode(manifestBytes)) as Map),
  );
  stdout.writeln(
    'OK: ${info.versionName} (build ${info.versionCode}), '
    '${info.assets.length} asset(s): ${info.assets.map((asset) => asset.abi).join(', ')}',
  );
  stdout.writeln('Signed for public key: $publicKey');
}
