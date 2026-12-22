import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../theme/tokens.dart';

class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.size = 48,
    this.backgroundColor,
  });

  // The person's avatar color comes from the av-* palette, picked from the
  // name so a person looks the same everywhere (stored hex values are ignored).
  UserAvatar.person(Person person, {super.key, this.size = 48})
      : name = person.displayName,
        backgroundColor = null;

  final String name;
  final double size;
  // Explicit override; when null, the av-* palette color for [name] is used.
  final Color? backgroundColor;

  /// Stable palette color for [name] (same name -> same color).
  static Color colorFor(String name) {
    final hash = name.codeUnits.fold<int>(7, (h, c) => (h * 31 + c) & 0x7fffffff);
    return SplitTokens.avatarPalette[hash % SplitTokens.avatarPalette.length];
  }

  @override
  Widget build(BuildContext context) {
    final initials = name
        .trim()
        .split(' ')
        .where((part) => part.isNotEmpty)
        .map((part) => part[0].toUpperCase())
        .take(2)
        .join();

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: backgroundColor ?? colorFor(name), shape: BoxShape.circle),
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(
          color: SplitTokens.onAvatar,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.4,
        ),
      ),
    );
  }
}
