import 'package:flutter/material.dart';

/// Square cover art with rounded corners. Shows a soft gradient placeholder
/// while loading or when there is no artwork / the image fails to load.
class Artwork extends StatelessWidget {
  const Artwork({
    super.key,
    this.url,
    this.size = 56,
    this.radius = 12,
    this.icon = Icons.music_note_rounded,
  });

  final String? url;
  final double size;
  final double radius;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [scheme.primaryContainer, scheme.secondaryContainer],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: size * 0.42,
        color: scheme.onPrimaryContainer.withValues(alpha: 0.7),
      ),
    );
    final raw = url;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: (raw == null || raw.isEmpty)
            ? fallback
            : Image.network(
                raw,
                width: size,
                height: size,
                fit: BoxFit.cover,
                // On the web many station logos are served without CORS
                // headers; fall back to an HTML <img> so they still show.
                webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                errorBuilder: (_, __, ___) => fallback,
                loadingBuilder: (context, child, progress) =>
                    progress == null ? child : fallback,
              ),
      ),
    );
  }
}
