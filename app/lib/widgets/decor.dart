import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models.dart';
import '../theme.dart';
import 'common.dart';
import 'fx.dart';
import 'art.dart';

// ---------------------------------------------------------------------------
// Decorations: animated avatar frames, entry rides, stickers and the SVIP
// privilege list. Ids match the server catalogue in server/src/config.js.
// ---------------------------------------------------------------------------

class FrameLook {
  const FrameLook(this.style, this.colors, {this.topper});
  final String style;
  final List<Color> colors;
  final String? topper;
}

const frameLooks = <String, FrameLook>{
  'rose_vine': FrameLook('petals', [Color(0xFFE5487D), Color(0xFFFFB3C7), Color(0xFF2FA36B)], topper: 'rose'),
  'firozi_wave': FrameLook('wave', [Color(0xFF27C2B0), Color(0xFF9BF3E6), Color(0xFF1B6F8F)]),
  'neon_pulse': FrameLook('pulse', [Color(0xFF9B6BFF), Color(0xFF6FB6FF), Color(0xFFE5487D)]),
  'zari_crown': FrameLook('ring', [Color(0xFFF2B544), Color(0xFFFFF1B8), Color(0xFFB7791F)], topper: 'crown'),
  'star_orbit': FrameLook('orbit', [Color(0xFFFFD36E), Color(0xFFFFFFFF), Color(0xFF6FB6FF)]),
  'peacock': FrameLook('feathers', [Color(0xFF1E9E8F), Color(0xFF3B5BDB), Color(0xFFF2B544)], topper: 'peacock'),
  'phoenix': FrameLook('flame', [Color(0xFFFF7A3D), Color(0xFFFFD36E), Color(0xFFE5487D)], topper: 'fire'),
  'galaxy': FrameLook('galaxy', [Color(0xFF6D3FE0), Color(0xFFE5487D), Color(0xFF27C2B0)], topper: 'sparkles'),
};

/// Animated picture frames (assets/frames/<id>.webp), drawn OUTER x the
/// avatar size. Colours tint the shop tile. Bought frames start with f_, the
/// ones that come with a job or a room role start with role_.
const imageFrames = <String, List<Color>>{
  'f_gulab': [Color(0xFFE11D48), Color(0xFFF2B544)],
  'f_dil': [Color(0xFFFF4D7A), Color(0xFFFFC2D1)],
  'f_sitare': [Color(0xFF1E3A8A), Color(0xFFF2B544)],
  'f_heera': [Color(0xFF7DD3FC), Color(0xFFE5E7EB)],
  'f_azdaha': [Color(0xFFB45309), Color(0xFFFDE68A)],
  'role_official': [Color(0xFF6D28D9), Color(0xFFF2B544)],
  'role_superadmin': [Color(0xFFC81E1E), Color(0xFFF2B544)],
  'role_manager': [Color(0xFF059669), Color(0xFFF2B544)],
  'role_bd': [Color(0xFF2563EB), Color(0xFFE5E7EB)],
  'role_agency': [Color(0xFFDB2777), Color(0xFFF3B7A6)],
  'role_host': [Color(0xFFF43F5E), Color(0xFFF2B544)],
  'role_room_owner': [Color(0xFFF2B544), Color(0xFF3A2A10)],
  'role_room_super': [Color(0xFF7C3AED), Color(0xFFF2B544)],
  'role_room_admin': [Color(0xFF0D9488), Color(0xFFE5E7EB)],
};
/// frame size / avatar size for each picture frame (matches the artwork)
const imageFrameOuter = <String, double>{'role_official': 1.8, 'role_superadmin': 1.62, 'role_manager': 1.65, 'role_bd': 1.6, 'role_agency': 1.7, 'role_host': 1.62, 'role_room_owner': 1.62, 'role_room_super': 1.78, 'role_room_admin': 1.62, 'f_gulab': 1.6, 'f_dil': 1.62, 'f_sitare': 1.62, 'f_heera': 1.66, 'f_azdaha': 1.7};

/// Frame a room gives its owner and supervisors while they sit in it.
String? roomRoleFrame(String? roomRole) => switch (roomRole) {
      'owner' => 'role_room_owner',
      'supervisor' => 'role_room_super',
      'admin' => 'role_room_admin',
      _ => null,
    };

bool hasFrameArt(String? id) => id != null && (frameLooks.containsKey(id) || imageFrames.containsKey(id));

class RideLook {
  const RideLook(this.emoji, this.colors, {this.flip = false});
  /// 3D art key (assets/3d/<key>.png)
  final String emoji;
  final List<Color> colors;
  /// mirror the art so the ride faces left (it drives in from the right)
  final bool flip;
}

const rideLooks = <String, RideLook>{
  'rickshaw': RideLook('rickshaw', [Color(0xFF16A394), Color(0xFFF2B544)]),
  'bike': RideLook('bike', [Color(0xFF1D4ED8), Color(0xFF38BDF8)], flip: true),
  'truck_art': RideLook('truck', [Color(0xFFE5487D), Color(0xFFF2B544)]),
  'sports_car': RideLook('car', [Color(0xFFB91C1C), Color(0xFFFFD36E)]),
  'royal_horse': RideLook('horse', [Color(0xFF8E1C2E), Color(0xFFF2B544)]),
  'magic_carpet': RideLook('genie', [Color(0xFF6D3FE0), Color(0xFF27C2B0)]),
  'dragon': RideLook('dragon', [Color(0xFF166534), Color(0xFFFFD36E)], flip: true),
  'jet': RideLook('airplane', [Color(0xFF334155), Color(0xFF93C5FD)]),
};

/// A ride's 3D art, mirrored when needed.
Widget rideArt(String? rideId, double size, {bool glow = false}) {
  final look = rideLooks[rideId];
  if (look == null) return Art3d('sparkles', size: size);
  final img = Art3d(look.emoji, size: size, glow: glow ? look.colors[1] : null);
  return look.flip ? Transform.flip(flipX: true, child: img) : img;
}

const rideNames = <String, String>{
  'rickshaw': 'Colorful rickshaw', 'bike': 'Sports bike', 'truck_art': 'Truck art', 'sports_car': 'Red sports car',
  'royal_horse': 'Royal horse', 'magic_carpet': 'Magic carpet', 'dragon': 'Dragon', 'jet': 'Private jet',
};

/// Animated decorative ring around an avatar. [size] is the avatar size; the
/// frame takes about 30% extra room around it.
class DecorFrame extends StatefulWidget {
  const DecorFrame({super.key, required this.frameId, required this.size, required this.child});
  final String frameId;
  final double size;
  final Widget child;
  static double outer(double size, [String? frameId]) => size * (imageFrameOuter[frameId] ?? 1.3);
  @override
  State<DecorFrame> createState() => _DecorFrameState();
}

class _DecorFrameState extends State<DecorFrame> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (imageFrames.containsKey(widget.frameId)) {
      // animated picture frame: the avatar sits in the hole in the middle
      final o = DecorFrame.outer(widget.size, widget.frameId);
      return SizedBox(
        width: o,
        height: o,
        child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
          widget.child,
          IgnorePointer(
            child: Image.asset('assets/frames/${widget.frameId}.webp', width: o, height: o, fit: BoxFit.contain, gaplessPlayback: true, filterQuality: FilterQuality.medium),
          ),
        ]),
      );
    }
    final look = frameLooks[widget.frameId];
    if (look == null) return widget.child;
    final still = reduceMotion(context);
    final o = DecorFrame.outer(widget.size);
    return SizedBox(
      width: o,
      height: o,
      child: AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final t = still ? 0.0 : _c.value;
          return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            Positioned.fill(child: CustomPaint(painter: _FramePainter(look, t, widget.size))),
            child!,
            if (look.topper != null)
              Positioned(
                top: -widget.size * 0.12 + math.sin(t * math.pi * 4) * 2,
                child: Art3d(look.topper!, size: widget.size * 0.36),
              ),
          ]);
        },
      ),
    );
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.look, this.t, this.avatar);
  final FrameLook look;
  final double t;
  final double avatar;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = avatar / 2 + avatar * 0.05;
    final w = avatar * 0.09;
    final cols = look.colors;
    final rect = Rect.fromCircle(center: c, radius: r);
    final spin = t * math.pi * 2;

    // soft glow
    canvas.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 2.2
      ..color = cols[0].withAlpha(90)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, w));
    // base metallic ring
    canvas.drawCircle(c, r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..shader = SweepGradient(colors: [cols[0], cols[1], cols[2], cols[1], cols[0]], transform: GradientRotation(spin)).createShader(rect));

    switch (look.style) {
      case 'petals':
        for (var i = 0; i < 10; i++) {
          final a = spin * 0.5 + i * math.pi / 5;
          final p = c + Offset(math.cos(a), math.sin(a)) * (r + w * 0.6);
          canvas.save();
          canvas.translate(p.dx, p.dy);
          canvas.rotate(a + math.pi / 2);
          canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: w * 1.3, height: w * 2.2), Paint()..color = i.isEven ? cols[0] : cols[2]);
          canvas.restore();
        }
      case 'wave':
        final path = Path();
        for (var i = 0; i <= 120; i++) {
          final a = i / 120 * math.pi * 2;
          final rr = r + w * 0.9 + math.sin(a * 8 + spin * 2) * w * 0.5;
          final p = c + Offset(math.cos(a), math.sin(a)) * rr;
          if (i == 0) {
            path.moveTo(p.dx, p.dy);
          } else {
            path.lineTo(p.dx, p.dy);
          }
        }
        canvas.drawPath(path, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.4
          ..color = cols[1]);
      case 'pulse':
        for (var k = 0; k < 2; k++) {
          final p = (t * 2 + k * 0.5) % 1.0;
          canvas.drawCircle(c, r + w * 0.5 + p * avatar * 0.16, Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.5 * (1 - p) + 0.5
            ..color = cols[k].withAlpha((220 * (1 - p)).round()));
        }
      case 'orbit':
        for (var k = 0; k < 3; k++) {
          final a = -spin * 1.5 + k * math.pi * 2 / 3;
          _star(canvas, c + Offset(math.cos(a), math.sin(a)) * (r + w * 1.1), w * 0.9, cols[k == 0 ? 1 : 0]);
        }
      case 'feathers':
        for (var i = 0; i < 12; i++) {
          final a = i * math.pi / 6 + math.sin(spin) * 0.05;
          final p = c + Offset(math.cos(a), math.sin(a)) * (r + w * 0.9);
          canvas.save();
          canvas.translate(p.dx, p.dy);
          canvas.rotate(a + math.pi / 2);
          canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: w * 1.5, height: w * 2.4), Paint()..color = cols[0]);
          canvas.drawCircle(Offset.zero, w * 0.55, Paint()..color = cols[1]);
          canvas.drawCircle(Offset.zero, w * 0.25, Paint()..color = cols[2]);
          canvas.restore();
        }
      case 'flame':
        for (var i = 0; i < 16; i++) {
          final a = i * math.pi / 8;
          final h = w * (1.2 + 0.7 * math.sin(spin * 3 + i * 1.7).abs());
          final base = c + Offset(math.cos(a), math.sin(a)) * (r + w * 0.3);
          final tip = c + Offset(math.cos(a), math.sin(a)) * (r + w * 0.3 + h);
          final side = Offset(-math.sin(a), math.cos(a)) * w * 0.45;
          final path = Path()
            ..moveTo(base.dx + side.dx, base.dy + side.dy)
            ..quadraticBezierTo(tip.dx, tip.dy, base.dx - side.dx, base.dy - side.dy)
            ..close();
          canvas.drawPath(path, Paint()..shader = LinearGradient(colors: [cols[0], cols[1]]).createShader(Rect.fromPoints(base, tip)));
        }
      case 'galaxy':
        final rnd = math.Random(7);
        for (var i = 0; i < 18; i++) {
          final a = rnd.nextDouble() * math.pi * 2 + spin * 0.3;
          final d = r + w * (0.4 + rnd.nextDouble() * 1.4);
          final tw = (math.sin(spin * 2 + i) + 1) / 2;
          canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * d, 0.8 + tw * w * 0.3, Paint()..color = cols[i % 3].withAlpha((120 + 135 * tw).round()));
        }
      default:
        canvas.drawCircle(c, r - w * 0.7, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = cols[1]);
    }
  }

  void _star(Canvas canvas, Offset p, double s, Color color) {
    final path = Path()
      ..moveTo(p.dx, p.dy - s)
      ..quadraticBezierTo(p.dx, p.dy, p.dx + s, p.dy)
      ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy + s)
      ..quadraticBezierTo(p.dx, p.dy, p.dx - s, p.dy)
      ..quadraticBezierTo(p.dx, p.dy, p.dx, p.dy - s);
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.t != t || old.look != look;
}

// ---------------------------------------------------------------------------
// Entry ride banner. [t] runs 0→1 over the whole entry.
// ---------------------------------------------------------------------------

class RideEntry extends StatelessWidget {
  const RideEntry({super.key, required this.user, required this.t, required this.width});
  final AppUser user;
  final double t;
  final double width;

  @override
  Widget build(BuildContext context) {
    final rideId = user.ride;
    final look = rideLooks[rideId] ?? const RideLook('✨', [AppColors.raised, AppColors.zari]);
    final big = user.svipLevel >= 4 || user.queen;
    final h = big ? 64.0 : 54.0;
    // phases: drive in, hold with a shine sweep, drive out to the left
    final inT = Curves.easeOutCubic.transform((t / 0.28).clamp(0.0, 1.0));
    final outT = Curves.easeInCubic.transform(((t - 0.82) / 0.18).clamp(0.0, 1.0));
    final x = width * (1 - inT) - width * 1.2 * outT;
    final moving = t < 0.28 || t > 0.82;
    final bob = math.sin(t * math.pi * 14) * (moving ? 3 : 1.5);
    final shine = ((t - 0.3) / 0.45).clamp(0.0, 1.0);

    return Transform.translate(
      offset: Offset(x, 0),
      child: SizedBox(
        height: h + 20,
        child: Stack(clipBehavior: Clip.none, children: [
          // speed lines behind the ride
          if (moving)
            Positioned(
              left: 40,
              top: 10,
              width: 120,
              height: h,
              child: CustomPaint(painter: _SpeedLines(look.colors[1], t)),
            ),
          // banner
          Positioned(
            left: 34,
            right: 0,
            top: 10,
            height: h,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(h / 2),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [look.colors[0], look.colors[0].withAlpha(170), look.colors[1].withAlpha(60)]),
                  border: Border.all(color: look.colors[1], width: 1.5),
                  borderRadius: BorderRadius.circular(h / 2),
                ),
                child: Stack(children: [
                  // shine sweep
                  Positioned(
                    left: -80 + (width + 80) * shine,
                    top: 0,
                    bottom: 0,
                    width: 60,
                    child: Transform(
                      transform: Matrix4.skewX(-0.4),
                      child: Container(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.white.withAlpha(0), Colors.white.withAlpha(90), Colors.white.withAlpha(0)]))),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.only(left: h * 0.95, right: 12),
                    child: Row(children: [
                      FramedAvatar(user: user, size: h * 0.62),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(user.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: display(big ? 18 : 16, color: Colors.white)),
                          Text(rideId == null ? 'joined the room' : 'arrived on ${rideNames[rideId] ?? ''}', maxLines: 1, style: TextStyle(fontSize: 12, color: look.colors[1], fontWeight: FontWeight.w700)),
                        ]),
                      ),
                      if (user.svipLevel > 0) Pill('SVIP${user.svipLevel}', color: Colors.black26, fg: const Color(0xFFFFE58A)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          // the ride itself, leading the banner
          Positioned(
            left: 0,
            top: bob,
            child: rideArt(rideId, h * 1.25, glow: true),
          ),
        ]),
      ),
    );
  }
}

class _SpeedLines extends CustomPainter {
  _SpeedLines(this.color, this.t);
  final Color color;
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(3);
    for (var i = 0; i < 7; i++) {
      final y = size.height * (0.15 + 0.7 * rnd.nextDouble());
      final len = size.width * (0.3 + 0.5 * rnd.nextDouble());
      final x = size.width * 0.3 + ((t * 900 + i * 37) % (size.width * 0.7));
      canvas.drawLine(Offset(x, y), Offset(x + len, y), Paint()
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(colors: [color, color.withAlpha(0)]).createShader(Rect.fromLTWH(x, y - 1, len, 2)));
    }
  }

  @override
  bool shouldRepaint(_SpeedLines old) => old.t != t;
}

// ---------------------------------------------------------------------------
// Stickers
// ---------------------------------------------------------------------------

/// A sticker that pops over a seat, plays its motion once and fades away.
class StickerPop extends StatefulWidget {
  const StickerPop({super.key, required this.emoji, this.size = 40});
  final String emoji;
  final double size;
  @override
  State<StickerPop> createState() => _StickerPopState();
}

class _StickerPopState extends State<StickerPop> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.emoji.codeUnits.fold<int>(0, (a, b) => a + b) % 3; // 0 bounce, 1 spin, 2 heartbeat
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final t = _c.value;
          final pop = Curves.elasticOut.transform((t / 0.35).clamp(0.0, 1.0));
          final fade = t > 0.8 ? 1 - (t - 0.8) / 0.2 : 1.0;
          double dy = 0, angle = 0, scale = pop;
          if (style == 0) dy = -(math.sin(t * math.pi * 6).abs()) * widget.size * 0.25;
          if (style == 1) angle = math.sin(t * math.pi * 4) * 0.5;
          if (style == 2) scale = pop * (1 + 0.15 * math.sin(t * math.pi * 10).abs());
          return Opacity(
            opacity: fade.clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(0, dy),
              child: Transform.rotate(angle: angle, child: Transform.scale(scale: scale, child: Art3d(widget.emoji, size: widget.size * 1.15))),
            ),
          );
        },
      ),
    );
  }
}

/// Idle bob for a sticker or ride shown in a grid.
class Bobbing extends StatefulWidget {
  const Bobbing({super.key, required this.child, this.amount = 4, this.delay = 0});
  final Widget child;
  final double amount;
  final double delay;
  @override
  State<Bobbing> createState() => _BobbingState();
}

class _BobbingState extends State<Bobbing> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) => Transform.translate(offset: Offset(0, math.sin((_c.value + widget.delay) * math.pi * 2) * widget.amount), child: child),
    );
  }
}

// ---------------------------------------------------------------------------
// SVIP privileges (mirror of SVIP_PRIVILEGES on the server)
// ---------------------------------------------------------------------------

class Privilege {
  const Privilege(this.name, this.from, this.icon, this.color);
  final String name;
  final int from;
  final IconData icon;
  final Color color;
}

const svipPrivileges = <Privilege>[
  Privilege('SVIP badge', 1, Icons.verified, Color(0xFFF2B544)),
  Privilege('SVIP frame', 1, Icons.blur_circular, Color(0xFFE5487D)),
  Privilege('Free entry ride', 1, Icons.directions_car_filled, Color(0xFF27C2B0)),
  Privilege('Colored name', 2, Icons.format_color_text, Color(0xFF5EEAD4)),
  Privilege('Love stickers', 2, Icons.favorite, Color(0xFFFF7AA8)),
  Privilege('Chat bubble', 3, Icons.chat_bubble, Color(0xFF6FB6FF)),
  Privilege('Colored mic wave', 3, Icons.graphic_eq, Color(0xFF8FE39B)),
  Privilege('Big entry banner', 4, Icons.campaign, Color(0xFFFF9D5C)),
  Privilege('Royal stickers', 5, Icons.emoji_events, Color(0xFFFFD36E)),
  Privilege('Kick protection', 5, Icons.shield, Color(0xFF9B6BFF)),
  Privilege('Store 10% off', 6, Icons.local_offer, Color(0xFF38BDF8)),
  Privilege('Animated GIF photo', 6, Icons.gif_box, Color(0xFFE879F9)),
  Privilege('Secret profile visits', 7, Icons.visibility_off, Color(0xFF94A3B8)),
  Privilege('Store 20% off', 8, Icons.sell, Color(0xFFF87171)),
];

/// SVIP level needed for an animated (GIF / WebP) profile photo; same as the server
const gifAvatarSvip = 6;

const svipRides = [null, 'rickshaw', 'rickshaw', 'bike', 'truck_art', 'sports_car', 'royal_horse', 'magic_carpet', 'dragon'];

class SvipPrivilegesGrid extends StatelessWidget {
  const SvipPrivilegesGrid({super.key, required this.level});
  final int level;
  @override
  Widget build(BuildContext context) {
    final w = (MediaQuery.of(context).size.width - 44) / 3;
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (var i = 0; i < svipPrivileges.length; i++)
        _PrivTile(p: svipPrivileges[i], on: level >= svipPrivileges[i].from, width: w, index: i),
    ]);
  }
}

class _PrivTile extends StatelessWidget {
  const _PrivTile({required this.p, required this.on, required this.width, required this.index});
  final Privilege p;
  final bool on;
  final double width;
  final int index;
  @override
  Widget build(BuildContext context) => AnimatedOpacity(
        duration: const Duration(milliseconds: 250),
        opacity: on ? 1 : 0.42,
        child: Container(
          width: width,
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            color: Colors.white.withAlpha(on ? 22 : 10),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: on ? p.color.withAlpha(160) : Colors.white24),
          ),
          child: Column(children: [
            Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [p.color, p.color.withAlpha(60)]),
                  boxShadow: on ? [BoxShadow(color: p.color.withAlpha(110), blurRadius: 14)] : null,
                ),
                child: Icon(p.icon, color: Colors.white, size: 22),
              ),
              if (!on) const Positioned(right: -4, bottom: -4, child: Icon(Icons.lock, size: 16, color: Colors.white70)),
            ]),
            const SizedBox(height: 8),
            Text(p.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFF3E3C3))),
            Text('SVIP${p.from}+', style: TextStyle(fontSize: 10, color: p.color)),
          ]),
        ),
      );
}
