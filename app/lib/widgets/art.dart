import 'package:flutter/material.dart';

/// 3D artwork bundled in assets/3d (Microsoft Fluent Emoji 3D, MIT licence).
/// Gifts, stickers, rides and badges are drawn from these images by key.
const art3dKeys = <String>{
  'rose', 'chai', 'heart', 'lollipop', 'mic', 'kiss', 'cake', 'crown', 'teddy', 'bouquet', 'ring', 'love_letter',
  'car', 'helicopter', 'rocket', 'yacht', 'castle', 'dragon', 'lion', 'planet', 'lucky_clover',
  'rickshaw', 'bike', 'truck', 'horse', 'genie', 'airplane',
  'coin', 'gem', 'money_bag', 'trophy', 'gift', 'party', 'sparkles', 'fire', 'peacock', 'eagle', 'tiger',
  'glowing_star', 'fireworks', 'balloon', 'confetti', 'calendar', 'camera', 'shield', 'crossed_swords', 'musical_notes', 'hundred',
  's_joy', 's_hearteyes', 's_party', 's_cool', 's_cry', 's_angry', 's_clap', 's_pray', 's_rofl', 's_sleep', 's_think', 's_wave',
  's_sparkheart', 's_arrowheart', 's_smilehearts', 's_hearthands', 's_revolving', 's_blowkiss',
};

String art3dPath(String key) => 'assets/3d/$key.png';

class Art3d extends StatelessWidget {
  const Art3d(this.artKey, {super.key, this.size = 40, this.glow});
  final String artKey;
  final double size;
  /// optional soft glow behind the art
  final Color? glow;

  @override
  Widget build(BuildContext context) {
    final img = art3dKeys.contains(artKey)
        ? Image.asset(art3dPath(artKey), width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium, gaplessPlayback: true)
        : SizedBox(width: size, height: size, child: FittedBox(child: Text(artKey))); // old emoji data still renders
    if (glow == null) return img;
    return Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
      Container(
        width: size * 0.9,
        height: size * 0.9,
        decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: glow!.withAlpha(140), blurRadius: size * 0.45, spreadRadius: size * 0.05)]),
      ),
      img,
    ]);
  }
}

/// Gold coin and diamond used wherever balances and prices appear.
class CoinIcon extends StatelessWidget {
  const CoinIcon({super.key, this.size = 18});
  final double size;
  @override
  Widget build(BuildContext context) => Art3d('coin', size: size);
}

class GemIcon extends StatelessWidget {
  const GemIcon({super.key, this.size = 18});
  final double size;
  @override
  Widget build(BuildContext context) => Art3d('gem', size: size);
}

/// A bundled banner (assets/banners/<name>.webp) or a remote one (https URL).
Widget bannerImage(String name, {BoxFit fit = BoxFit.cover}) {
  if (name.startsWith('http')) {
    return Image.network(name, fit: fit, errorBuilder: (_, __, ___) => const SizedBox());
  }
  return Image.asset('assets/banners/$name.webp', fit: fit, errorBuilder: (_, __, ___) => const SizedBox());
}

/// Room background art by room theme.
String roomBackground(String? theme) {
  switch (theme) {
    case 'raat':
      return 'assets/bg/room_raat.webp';
    case 'gulab':
      return 'assets/bg/room_gulab.webp';
    case 'zumurrad':
      return 'assets/bg/room_zumurrad.webp';
    default:
      return 'assets/bg/room_mahal.webp';
  }
}

const roomThemes = [('mahal', 'Shahi mahal'), ('raat', 'Taaron bhari raat'), ('gulab', 'Gulabi'), ('zumurrad', 'Zumurrad')];
