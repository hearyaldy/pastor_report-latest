import 'package:flutter/material.dart';

/// Google account photo takes precedence over an optional local image.
class AccountAvatar extends StatelessWidget {
  const AccountAvatar({
    super.key,
    required this.displayName,
    this.photoUrl,
    this.fallbackImage,
    this.radius = 24,
  });

  final String displayName;
  final String? photoUrl;
  final ImageProvider? fallbackImage;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final name = displayName.trim();
    final initial = name.isEmpty ? 'U' : name.characters.first.toUpperCase();
    final fallback = ColoredBox(
      color: colors.primary.withAlpha(24),
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            fontSize: radius * 0.8,
            fontWeight: FontWeight.w600,
            color: colors.primary,
          ),
        ),
      ),
    );
    final url = photoUrl?.trim();
    final ImageProvider? image = url != null && url.isNotEmpty
        ? NetworkImage(url)
        : fallbackImage;

    return Semantics(
      label: name.isEmpty ? 'Account photo' : '$name’s account photo',
      image: true,
      child: ExcludeSemantics(
        child: ClipOval(
          child: SizedBox.square(
            dimension: radius * 2,
            child: image == null
                ? fallback
                : Image(
                    image: image,
                    fit: BoxFit.cover,
                    filterQuality: FilterQuality.medium,
                    frameBuilder:
                        (context, child, frame, loadedSynchronously) =>
                            loadedSynchronously || frame != null
                            ? child
                            : fallback,
                    errorBuilder: (context, error, stackTrace) => fallback,
                  ),
          ),
        ),
      ),
    );
  }
}
