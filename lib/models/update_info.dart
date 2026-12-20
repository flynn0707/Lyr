/// One downloadable file attached to a signed update manifest.
class UpdateAsset {
  const UpdateAsset({required this.abi, required this.url, required this.size, required this.sha256});

  final String abi;
  final String url;
  final int size;
  final String sha256;

  factory UpdateAsset.fromJson(Map<String, dynamic> json) {
    final abi = json['abi'] as String? ?? 'universal';
    final url = json['url'] as String? ?? '';
    final size = (json['size'] as num?)?.toInt() ?? 0;
    final sha256 = (json['sha256'] as String? ?? '').toLowerCase();
    if (url.isEmpty) throw const FormatException('Update asset has no URL');
    if (!url.startsWith('https://')) throw const FormatException('Update asset URL must use HTTPS');
    if (sha256.length != 64 || !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256)) {
      throw const FormatException('Update asset has an invalid SHA-256');
    }
    return UpdateAsset(abi: abi, url: url, size: size, sha256: sha256);
  }
}

/// A verified, parsed update manifest.
class UpdateInfo {
  const UpdateInfo({
    required this.versionName,
    required this.versionCode,
    this.publishedAt,
    this.releaseNotes = '',
    this.releaseUrl,
    required this.assets,
  });

  final String versionName;
  final int versionCode;
  final DateTime? publishedAt;
  final String releaseNotes;
  final String? releaseUrl;
  final List<UpdateAsset> assets;

  /// Picks the best asset for the device's supported ABIs, preferring an
  /// exact ABI match and falling back to a universal APK.
  UpdateAsset? pickAssetFor(List<String> deviceAbis) {
    for (final abi in deviceAbis) {
      for (final asset in assets) {
        if (asset.abi == abi) return asset;
      }
    }
    for (final asset in assets) {
      if (asset.abi == 'universal') return asset;
    }
    return null;
  }

  factory UpdateInfo.fromJson(Map<String, dynamic> json) {
    final schema = (json['schema'] as num?)?.toInt() ?? 0;
    if (schema != 1) throw FormatException('Unsupported update manifest schema: $schema');
    final versionName = json['versionName'] as String? ?? '';
    final versionCode = (json['versionCode'] as num?)?.toInt() ?? 0;
    if (versionName.isEmpty || versionCode <= 0) {
      throw const FormatException('Update manifest is missing version information');
    }
    final rawAssets = json['assets'];
    if (rawAssets is! List || rawAssets.isEmpty) {
      throw const FormatException('Update manifest has no assets');
    }
    return UpdateInfo(
      versionName: versionName,
      versionCode: versionCode,
      publishedAt: DateTime.tryParse(json['publishedAt'] as String? ?? ''),
      releaseNotes: json['releaseNotes'] as String? ?? '',
      releaseUrl: json['releaseUrl'] as String?,
      assets: rawAssets
          .whereType<Map>()
          .map((item) => UpdateAsset.fromJson(Map<String, dynamic>.from(item)))
          .toList(),
    );
  }
}
