/// Thrown when an offline download fails; [message] is shown to the user.
class DownloadException implements Exception {
  const DownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}
