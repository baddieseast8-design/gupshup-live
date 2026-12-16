import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models.dart';
import 'art.dart';
import 'common.dart';
import 'badge_areas.dart';
import '../theme.dart';

/// One glossy tag: a jewel-like emblem on the left and a short label.
class Tag extends StatelessWidget {
  const Tag({
    super.key,
    required this.text,
    required this.colors,
    this.icon,
    this.art,
    this.fg = Colors.white,
    this.border,
    this.height = 20,
  });
  final String text;
  final List<Color> colors;
  final IconData? icon;
  final String? art; // key in assets/real or assets/3d
  final Color fg;
  final Color? border;
  final double height;

  @override
  Widget build(BuildContext context) {
    final h = height;
    final emblem = art != null
        ? Art3d(art!, size: h * 1.15)
        : icon != null
            ? Container(
                width: h - 4,
                height: h - 4,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withAlpha(60), border: Border.all(color: Colors.white.withAlpha(90), width: 0.8)),
                child: Icon(icon, size: h * 0.6, color: fg),
              )
            : null;
    return Container(
      height: h,
      padding: EdgeInsets.only(left: emblem == null ? h * 0.4 : 1, right: h * 0.4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(h / 2),
        gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
        border: Border.all(color: border ?? Colors.white.withAlpha(70), width: 1),
        boxShadow: [BoxShadow(color: colors.last.withAlpha(80), blurRadius: 4, offset: const Offset(0, 1))],
      ),
      foregroundDecoration: BoxDecoration(
        // glass shine on the top half
        borderRadius: BorderRadius.circular(h / 2),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withAlpha(70), Colors.white.withAlpha(0)],
          stops: const [0, 0.55],
        ),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (emblem != null) ...[emblem, SizedBox(width: h * 0.12)],
        Text(
          text,
          style: TextStyle(
            fontSize: h * 0.52,
            height: 1,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.2,
            color: fg,
            shadows: const [Shadow(color: Colors.black54, blurRadius: 2, offset: Offset(0, 1))],
          ),
        ),
      ]),
    );
  }
}

/// Badge artwork from assets/tags, with optional text written on it
/// (levels and the ID number change, so the app writes them).
class ProBadge extends StatelessWidget {
  const ProBadge(this.name, {super.key, this.text, this.height = 22, this.textColor = const Color(0xFFFFF4D6)});
  final String name;
  final String? text;
  final double height;
  final Color textColor;
  @override
  Widget build(BuildContext context) {
    final area = badgeAreas[name];
    final w = height * (area?.$3 ?? 2.8);
    final img = Image.asset('assets/tags/$name.webp', height: height, width: w, fit: BoxFit.contain, gaplessPlayback: true, filterQuality: FilterQuality.medium);
    if (text == null || area == null) return img;
    return SizedBox(
      width: w,
      height: height,
      child: Stack(children: [
        Positioned.fill(child: img),
        Positioned(
          left: w * area.$1,
          right: w * (1 - area.$2),
          top: 0,
          bottom: 0,
          child: Center(child: OutlinedText(text!, size: height * 0.5, color: textColor)),
        ),
      ]),
    );
  }
}

/// Bold cream text with a dark outline, for writing on badges.
class OutlinedText extends StatelessWidget {
  const OutlinedText(this.text, {super.key, required this.size, this.color = const Color(0xFFFFF4D6)});
  final String text;
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final base = display(size, color: color, weight: FontWeight.w800).copyWith(height: 1, letterSpacing: 0.3);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Stack(children: [
        Text(text, maxLines: 1, style: base.copyWith(foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = size * 0.22
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFF1E0C00))),
        Text(text, maxLines: 1, style: base),
      ]),
    );
  }
}

int _tier(int level) => (level ~/ 10).clamp(0, 5) + 1;

const _roleBadge = <String, String>{
  'owner': 'role_owner',
  'official': 'role_official',
  'superadmin': 'role_superadmin',
  'manager': 'role_manager',
  'bd': 'role_bd',
  'agency': 'role_agency',
  'host': 'role_host',
};

/// All the badges for a user, in a fixed order: job, room role, SVIP, Queen,
/// wealth level, charm level, family, reseller. [compact] keeps the first
/// three (for chat lines and small lists).
class UserTags extends StatelessWidget {
  const UserTags({super.key, required this.user, this.roomRole, this.compact = false, this.height});
  final AppUser user;
  final String? roomRole;
  final bool compact;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final h = height ?? (compact ? 17.0 : 22.0);
    final role = _roleBadge[user.role];
    final tags = <Widget>[
      if (role != null) ProBadge(role, height: h),
      if (roomRole == 'owner') ProBadge('room_owner', height: h),
      if (roomRole == 'supervisor') ProBadge('room_super', height: h),
      if (roomRole == 'admin') ProBadge('room_admin', height: h),
      if (user.svipLevel > 0) ProBadge('svip${user.svipLevel.clamp(1, 8)}', height: h),
      if (user.queen) ProBadge('queen', height: h),
      ProBadge('lv${_tier(user.wealthLevel)}', text: 'Lv ${user.wealthLevel}', height: h),
      if (!compact) ProBadge('ch${_tier(user.charmLevel)}', text: '${user.charmLevel}', height: h),
      if (!compact && user.familyBadge != null && user.familyBadge!.isNotEmpty) FamilyBadge(badge: user.familyBadge!, leader: user.familyRole == 'leader', height: h * 0.9),
      if (!compact && user.isReseller) ProBadge('reseller', height: h),
    ];
    final shown = compact ? tags.take(3).toList() : tags;
    return Wrap(spacing: 3, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: shown);
  }
}

/// The ID plate; tap to copy. SVIP and Queen get a gold plate, SVIP7+ a jewelled one.
class IdChip extends StatelessWidget {
  const IdChip({super.key, required this.user, this.copyable = true, this.height = 22});
  final AppUser user;
  final bool copyable;
  final double height;
  @override
  Widget build(BuildContext context) {
    // a special ID from the owner gets its own animated plate
    final pretty = user.prettyId;
    final shown = pretty ?? user.sid;
    final plate = pretty != null
        ? 'idp_${const {'gold', 'diamond', 'royal'}.contains(user.prettyStyle) ? user.prettyStyle : 'gold'}'
        : user.svipLevel >= 7
            ? 'id_diamond'
            : (user.svipLevel > 0 || user.queen)
                ? 'id_gold'
                : 'id_plain';
    final chip = ProBadge(plate, text: '$shown', height: pretty != null ? height * 1.15 : height, textColor: pretty != null ? const Color(0xFFFFE08A) : const Color(0xFFFFF4D6));
    if (!copyable) return chip;
    return GestureDetector(
      onTap: () {
        Clipboard.setData(ClipboardData(text: '$shown'));
        toast(context, 'ID copied');
      },
      child: chip,
    );
  }
}

/// Badges with the ID plate under them, the block shown under a name.
class TagsAndId extends StatelessWidget {
  const TagsAndId({super.key, required this.user, this.roomRole, this.copyable = true});
  final AppUser user;
  final String? roomRole;
  final bool copyable;
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 4),
        UserTags(user: user, roomRole: roomRole),
        const SizedBox(height: 5),
        IdChip(user: user, copyable: copyable),
      ]);
}
