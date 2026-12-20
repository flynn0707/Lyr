import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lyr/data/update/update_service.dart';

void main() {
  const manifestUrl = 'https://updates.test/update-manifest.json';
  const signatureUrl = 'https://updates.test/update-manifest.sig';
  final manifestBytes = Uint8List.fromList(utf8.encode(jsonEncode({
    'schema': 1,
    'versionName': '2.0.0',
    'versionCode': 7,
    'publishedAt': '2026-12-19T10:00:00Z',
    'releaseNotes': 'Big release',
    'releaseUrl': 'https://example.com/releases/v2.0.0',
    'assets': [
      {
        'abi': 'universal',
        'url': 'https://example.com/lyr-2.0.0-universal.apk',
        'size': 1234,
        'sha256': 'c' * 64,
      },
    ],
  })));

  late Ed25519 algorithm;
  late SimpleKeyPair keyPair;
  late String publicKeyBase64;
  late String signatureBase64;

  setUpAll(() async {
    algorithm = Ed25519();
    keyPair = await algorithm.newKeyPairFromSeed(List<int>.generate(32, (i) => i + 1));
    final publicKey = await keyPair.extractPublicKey();
    publicKeyBase64 = base64Encode(publicKey.bytes);
    final signature = await algorithm.sign(manifestBytes, keyPair: keyPair);
    signatureBase64 = base64Encode(signature.bytes);
  });

  MockClient buildClient({
    List<int>? manifest,
    String? signature,
    int manifestStatus = 200,
    int signatureStatus = 200,
  }) {
    return MockClient((request) async {
      if (request.url.toString() == manifestUrl) {
        return http.Response.bytes(manifest ?? manifestBytes, manifestStatus);
      }
      if (request.url.toString() == signatureUrl) {
        return http.Response(signature ?? '$signatureBase64\n', signatureStatus);
      }
      return http.Response('not found', 404);
    });
  }

  group('signatureUrlFor', () {
    test('replaces a .json manifest suffix with .sig', () {
      expect(
        signatureUrlFor(
          'https://github.com/flynn0707/Lyr/releases/latest/download/update-manifest.json',
        ),
        'https://github.com/flynn0707/Lyr/releases/latest/download/update-manifest.sig',
      );
      expect(
        signatureUrlFor('https://updates.test/manifest.json?channel=stable'),
        'https://updates.test/manifest.sig?channel=stable',
      );
    });

    test('appends .sig when the manifest URL has no .json suffix', () {
      expect(
        signatureUrlFor('https://updates.test/manifest'),
        'https://updates.test/manifest.sig',
      );
    });
  });

  group('verifyManifestSignature', () {
    test('accepts a valid Ed25519 signature', () async {
      final ok = await verifyManifestSignature(
        manifestBytes: manifestBytes,
        signatureBytes: base64Decode(signatureBase64),
        publicKeyBase64: publicKeyBase64,
      );
      expect(ok, isTrue);
    });

    test('rejects tampered content', () async {
      final tampered = Uint8List.fromList(manifestBytes)..[10] ^= 0x01;
      final ok = await verifyManifestSignature(
        manifestBytes: tampered,
        signatureBytes: base64Decode(signatureBase64),
        publicKeyBase64: publicKeyBase64,
      );
      expect(ok, isFalse);
    });

    test('rejects the wrong key and malformed inputs', () async {
      final otherKey = await algorithm.newKeyPairFromSeed(List<int>.filled(32, 9));
      final wrongPublic = base64Encode((await otherKey.extractPublicKey()).bytes);
      expect(
        await verifyManifestSignature(
          manifestBytes: manifestBytes,
          signatureBytes: base64Decode(signatureBase64),
          publicKeyBase64: wrongPublic,
        ),
        isFalse,
      );
      expect(
        await verifyManifestSignature(
          manifestBytes: manifestBytes,
          signatureBytes: [1, 2, 3],
          publicKeyBase64: publicKeyBase64,
        ),
        isFalse,
      );
      expect(
        await verifyManifestSignature(
          manifestBytes: manifestBytes,
          signatureBytes: base64Decode(signatureBase64),
          publicKeyBase64: 'not base64!',
        ),
        isFalse,
      );
    });
  });

  group('UpdateService.fetchLatest', () {
    test('returns the parsed manifest when the signature is valid', () async {
      final service = UpdateService(
        client: buildClient(),
        manifestUrl: manifestUrl,
        publicKeyBase64: publicKeyBase64,
      );
      final info = await service.fetchLatest();
      expect(info.versionName, '2.0.0');
      expect(info.versionCode, 7);
      expect(info.releaseNotes, 'Big release');
      expect(info.assets.single.abi, 'universal');
      expect(info.pickAssetFor(['arm64-v8a'])!.url, 'https://example.com/lyr-2.0.0-universal.apk');
    });

    test('rejects a manifest whose content changed after signing', () async {
      final tampered = Uint8List.fromList(manifestBytes);
      tampered[tampered.length - 5] ^= 0x01;
      final service = UpdateService(
        client: buildClient(manifest: tampered),
        manifestUrl: manifestUrl,
        publicKeyBase64: publicKeyBase64,
      );
      await expectLater(
        service.fetchLatest(),
        throwsA(isA<UpdateException>().having((e) => e.message, 'message', contains('security check'))),
      );
    });

    test('rejects a manifest signed with another key', () async {
      final otherKey = await algorithm.newKeyPairFromSeed(List<int>.filled(32, 5));
      final forgedSignature = await algorithm.sign(manifestBytes, keyPair: otherKey);
      final service = UpdateService(
        client: buildClient(signature: base64Encode(forgedSignature.bytes)),
        manifestUrl: manifestUrl,
        publicKeyBase64: publicKeyBase64,
      );
      await expectLater(service.fetchLatest(), throwsA(isA<UpdateException>()));
    });

    test('requires the detached signature to exist', () async {
      final service = UpdateService(
        client: buildClient(signatureStatus: 404),
        manifestUrl: manifestUrl,
        publicKeyBase64: publicKeyBase64,
      );
      await expectLater(
        service.fetchLatest(),
        throwsA(isA<UpdateException>().having((e) => e.message, 'message', contains('not signed'))),
      );
    });

    test('reports a missing manifest', () async {
      final service = UpdateService(
        client: buildClient(manifestStatus: 404),
        manifestUrl: manifestUrl,
        publicKeyBase64: publicKeyBase64,
      );
      await expectLater(service.fetchLatest(), throwsA(isA<UpdateException>()));
    });

    test('reports malformed signature text', () async {
      final service = UpdateService(
        client: buildClient(signature: '*** not base64 ***'),
        manifestUrl: manifestUrl,
        publicKeyBase64: publicKeyBase64,
      );
      await expectLater(
        service.fetchLatest(),
        throwsA(isA<UpdateException>().having((e) => e.message, 'message', contains('malformed'))),
      );
    });
  });
}
