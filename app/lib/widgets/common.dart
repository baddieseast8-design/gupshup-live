import '../config.dart';
import 'package:flutter/material.dart';
import '../models.dart';
import '../theme.dart';
import 'fx.dart';
import 'decor.dart';

class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.user, this.size = 44, this.ring, this.square = false});
  final AppUser? user;
  final double size;
  final Color? ring;
  final bool square;

  @override
  Widget build(BuildContext context) {
    final u = user;
    final color = u == null ? AppColors.surface : avatarColors[u.sid % avatarColors.length];
    final radius = square ? BorderRadius.circular(size * 0.2) : BorderRadius.circular(size / 2);
    Widget child = Center(
      child: Text(u?.initial ?? '', style: TextStyle(fontSize: size * 0.4, fontWeight: FontWeight.w800, color: const Color(0xFF0F0B1E))),
    );
    if (u?.avatar != null) {
      final fallback = child;
      // uploaded pictures come back as /avatars/<sid>; GIFs play on their own
      final url = u!.avatar!.startsWith('/') ? '$apiUrl${u.avatar}' : u.avatar!;
      child = Image.network(url, fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (_, __, ___) => fallback);
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: radius,
        border: ring == null ? null : Border.all(color: ring!, width: 2.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.color, this.fg = Colors.white, this.fontSize = 11});
  final String text;
  final Color color;
  final Color fg;
  final double fontSize;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w800, color: fg)),
      );
}

/// Badges shown under a user name: SVIP, levels, role.
class UserBadges extends StatelessWidget {
  const UserBadges({super.key, required this.user});
  final AppUser user;
  @override
  Widget build(BuildContext context) {
    final roleLabel = {'owner': 'Owner', 'official': 'Official', 'superadmin': 'SuperAdmin', 'manager': 'Manager', 'bd': 'BD', 'agency': 'Agency', 'host': 'Host', 'reseller': 'Reseller'}[user.role];
    return Wrap(spacing: 4, runSpacing: 4, children: [
      if (user.svipLevel > 0) Pill('SVIP${user.svipLevel}', color: const Color(0xFFB91C1C), fg: const Color(0xFFFFE58A)),
      if (user.queen) const Pill('Queen', color: Color(0xFF9F1239), fg: Color(0xFFFDE68A)),
      if (user.familyBadge != null && user.familyBadge!.isNotEmpty) FamilyBadge(badge: user.familyBadge!, leader: user.familyRole == 'leader'),
      Pill('Wealth ${user.wealthLevel}', color: const Color(0xFFCA8A04)),
      Pill('Charm ${user.charmLevel}', color: const Color(0xFF15803D)),
      if (roleLabel != null) Pill(roleLabel, color: const Color(0xFF450A0A)),
    ]);
  }
}

/// Family tag next to a name: a small shield-like gradient chip.
class FamilyBadge extends StatelessWidget {
  const FamilyBadge({super.key, required this.badge, this.leader = false});
  final String badge;
  final bool leader;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: leader ? const [Color(0xFFF2B544), Color(0xFFE5487D)] : const [Color(0xFF27C2B0), Color(0xFF3B5BDB)]),
          borderRadius: const BorderRadius.only(topLeft: Radius.circular(8), topRight: Radius.circular(3), bottomLeft: Radius.circular(3), bottomRight: Radius.circular(8)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(leader ? Icons.shield : Icons.shield_outlined, size: 10, color: Colors.white),
          const SizedBox(width: 2),
          Text(badge, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
        ]),
      );
}

/// Name colored by SVIP level (SVIP "color name" perk).
Color nameColor(AppUser u) {
  if (u.queen) return const Color(0xFFFF7A7A);
  const c = [Colors.white, Colors.white, Color(0xFF5EEAD4), Color(0xFF4ADE80), Color(0xFF38BDF8), Color(0xFF60A5FA), Color(0xFFC084FC), Color(0xFFFB923C), Color(0xFFF87171)];
  return c[u.svipLevel.clamp(0, 8)];
}

String countryFlagLabel(String code) => code.toUpperCase();

void toast(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

String fmt(int n) {
  if (n < 0) return '-${fmt(-n)}';
  final s = n.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}


/// Avatar with the SVIP / Queen frame when the user has one.
class FramedAvatar extends StatelessWidget {
  const FramedAvatar({super.key, required this.user, this.size = 44});
  final AppUser user;
  final double size;
  @override
  Widget build(BuildContext context) {
    final a = Avatar(user: user, size: size);
    // a bought frame first, then the room's owner/supervisor frame, then the job frame
    final frame = [user.frame, roomRoleFrame(user.roomRole), user.roleFrame].firstWhere(hasFrameArt, orElse: () => null);
    if (frame != null) {
      // keep the same footprint as the SVIP ring so layouts don't jump
      final o = DecorFrame.outer(size, frame);
      return SizedBox(
        width: size + 8,
        height: size + 8,
        child: OverflowBox(maxWidth: o, maxHeight: o, child: DecorFrame(frameId: frame, size: size, child: a)),
      );
    }
    if (user.svipLevel <= 0 && !user.queen) return a;
    return SvipFrame(level: user.svipLevel, queen: user.queen, size: size, child: a);
  }
}
