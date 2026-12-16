import '../config.dart';
import 'package:flutter/material.dart';

/// Artwork by key. Real photo cut-outs (assets/real, from Pixabay and Pexels
/// free-licence photos) win; stickers and small badges use the 3D emoji in
/// assets/3d (Microsoft Fluent Emoji 3D, MIT licence).
const art3dKeys = <String>{
  'rose', 'chai', 'heart', 'lollipop', 'mic', 'kiss', 'cake', 'crown', 'teddy', 'bouquet', 'ring', 'love_letter',
  'car', 'helicopter', 'rocket', 'yacht', 'castle', 'dragon', 'lion', 'planet', 'lucky_clover',
  'rickshaw', 'bike', 'truck', 'horse', 'genie', 'airplane',
  'coin', 'gem', 'money_bag', 'trophy', 'gift', 'party', 'sparkles', 'fire', 'peacock', 'eagle', 'tiger',
  'glowing_star', 'fireworks', 'balloon', 'confetti', 'calendar', 'camera', 'shield', 'crossed_swords', 'musical_notes', 'hundred',
  's_joy', 's_hearteyes', 's_party', 's_cool', 's_cry', 's_angry', 's_clap', 's_pray', 's_rofl', 's_sleep', 's_think', 's_wave',
  's_sparkheart', 's_arrowheart', 's_smilehearts', 's_hearthands', 's_revolving', 's_blowkiss',
};

/// Real photo cut-outs (assets/real/<key>.webp). Where a key has one, it is
/// drawn instead of the 3D emoji: gifts, rides, coins, gems, trophies.
const realArtKeys = <String>{
  'rose', 'chai', 'heart', 'lollipop', 'mic', 'kiss', 'cake', 'crown', 'teddy', 'bouquet', 'ring', 'love_letter',
  'car', 'helicopter', 'rocket', 'yacht', 'castle', 'dragon', 'lion', 'planet', 'lucky_clover',
  'rickshaw', 'bike', 'truck', 'horse', 'genie', 'airplane',
  'coin', 'gem', 'money_bag', 'trophy', 'gift',
};

/// Gifts with a full-screen photo animation (assets/fx/<id>.webp).
const giftFxKeys = <String>{
  'car', 'helicopter', 'rocket', 'yacht', 'castle', 'dragon', 'lion', 'planet',
  'crown', 'teddy', 'bouquet', 'love_letter', 'ring',
};
String giftFxPath(String id) => 'assets/fx/$id.webp';

String art3dPath(String key) => realArtKeys.contains(key) ? 'assets/real/$key.webp' : 'assets/3d/$key.png';

class Art3d extends StatelessWidget {
  const Art3d(this.artKey, {super.key, this.size = 40, this.glow});
  final String artKey;
  final double size;
  /// optional soft glow behind the art
  final Color? glow;

  @override
  Widget build(BuildContext context) {
    final img = (art3dKeys.contains(artKey) || realArtKeys.contains(artKey))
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
  if (name.startsWith('http') || name.startsWith('/')) {
    // banners uploaded in the control room come back as /banners/<id>
    final url = name.startsWith('/') ? '$apiUrl$name' : name;
    return Image.network(url, fit: fit, errorBuilder: (_, __, ___) => const SizedBox());
  }
  return Image.asset('assets/banners/$name.webp', fit: fit, errorBuilder: (_, __, ___) => const SizedBox());
}

/// Room background art by room theme.
String roomBackground(String? theme) {
  for (final t in roomThemes) {
    if (t.$1 == theme) return 'assets/bg/room_${t.$1}.webp';
  }
  return 'assets/bg/room_mahal.webp';
}

/// Moving effect drawn over each room background.
String roomEffect(String? theme) {
  for (final t in roomThemes) {
    if (t.$1 == theme) return t.$3;
  }
  return 'dust';
}

/// (id, name, motion). Every background moves: see widgets/room_motion.dart.
const roomThemes = [
  ('mahal', 'Royal palace', 'dust'),
  ('raat', 'Starry night', 'twinkle'),
  ('gulab', 'Rose petals', 'petals'),
  ('zumurrad', 'Fireflies', 'fireflies'),
  ('rain', 'Rainy city', 'rain'),
  ('galaxy', 'Shooting stars', 'meteors'),
  ('party', 'Party lights', 'beams'),
  ('snow', 'Snowfall', 'snow'),
];

/// Server pictures come back as /covers/.. or /banners/..; turn them into full links.
String absUrl(String u) => u.startsWith('/') ? '$apiUrl$u' : u;
