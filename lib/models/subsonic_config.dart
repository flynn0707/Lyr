/// Connection details for a Subsonic-compatible music server (Navidrome,
/// Gonic, Airsonic, Nextcloud Music, ...). Stored only on this device.
class SubsonicConfig {
  const SubsonicConfig({required this.serverUrl, required this.username, required this.password});

  final String serverUrl;
  final String username;
  final String password;

  bool get isComplete =>
      serverUrl.trim().isNotEmpty && username.trim().isNotEmpty && password.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'serverUrl': serverUrl,
        'username': username,
        'password': password,
      };

  factory SubsonicConfig.fromJson(Map<String, dynamic> json) => SubsonicConfig(
        serverUrl: json['serverUrl'] as String? ?? '',
        username: json['username'] as String? ?? '',
        password: json['password'] as String? ?? '',
      );

  @override
  bool operator ==(Object other) =>
      other is SubsonicConfig &&
      other.serverUrl == serverUrl &&
      other.username == username &&
      other.password == password;

  @override
  int get hashCode => Object.hash(serverUrl, username, password);
}
