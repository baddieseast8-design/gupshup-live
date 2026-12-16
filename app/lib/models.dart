int _i(dynamic v) => v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? 0);

class AppUser {
  final int id;
  final int sid;
  final String name;
  final String? avatar;
  final String country;
  final String role;
  final int wealthLevel;
  final int charmLevel;
  final int svipLevel;
  final String? svipUntil;
  final bool queen;
  final int coins;
  final int diamonds;
  final int beans;
  final String? resellerType;
  final bool resellerSuspended;
  final String? frame;
  final String? ride;
  /// family badge text and role (leader / elder / member), null if not in a family
  final String? familyBadge;
  final String? familyRole;
  /// animated frame that comes with the user's job (role_host, role_bd, ...)
  final String? roleFrame;
  /// owner / admin of the room whose seat this user is on (seat lists only)
  final String? roomRole;
  /// special (VIP) ID number given by the owner, shown instead of the SID
  final int? prettyId;
  final String? prettyStyle;

  AppUser({
    required this.id,
    required this.sid,
    required this.name,
    this.avatar,
    this.country = 'PK',
    this.role = 'user',
    this.wealthLevel = 0,
    this.charmLevel = 0,
    this.svipLevel = 0,
    this.svipUntil,
    this.queen = false,
    this.coins = 0,
    this.diamonds = 0,
    this.beans = 0,
    this.resellerType,
    this.resellerSuspended = false,
    this.frame,
    this.ride,
    this.familyBadge,
    this.familyRole,
    this.roleFrame,
    this.roomRole,
    this.prettyId,
    this.prettyStyle,
  });

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: _i(j['id']),
        sid: _i(j['sid']),
        name: (j['name'] ?? '') as String,
        avatar: j['avatar'] as String?,
        country: (j['country'] ?? 'PK') as String,
        role: (j['role'] ?? 'user') as String,
        wealthLevel: _i(j['wealthLevel']),
        charmLevel: _i(j['charmLevel']),
        svipLevel: _i(j['svipLevel']),
        svipUntil: j['svipUntil'] as String?,
        queen: j['queen'] == true,
        coins: _i(j['coins']),
        diamonds: _i(j['diamonds']),
        beans: _i(j['beans']),
        resellerType: j['resellerType'] as String?,
        resellerSuspended: j['resellerSuspended'] == true,
        frame: j['frame'] as String?,
        ride: j['ride'] as String?,
        familyBadge: (j['family'] as Map?)?['badge'] as String?,
        familyRole: (j['family'] as Map?)?['role'] as String?,
        roleFrame: j['roleFrame'] as String?,
        roomRole: j['roomRole'] as String?,
        prettyId: j['prettyId'] == null ? null : asInt(j['prettyId']),
        prettyStyle: j['prettyStyle'] as String?,
      );

  bool get isReseller => resellerType != null;
  bool get isStaff => role == 'superadmin' || role == 'manager' || role == 'bd' || role == 'agency';
  String get initial => name.isEmpty ? '?' : String.fromCharCode(name.runes.first).toUpperCase();
}

class RoomCard {
  final int rid;
  final String title;
  final String? cover;
  final String country;
  final int level;
  final bool locked;
  final int online;
  final AppUser owner;

  RoomCard({required this.rid, required this.title, this.cover, required this.country, required this.level, required this.locked, required this.online, required this.owner});

  factory RoomCard.fromJson(Map<String, dynamic> j) => RoomCard(
        rid: _i(j['rid']),
        title: j['title'] as String,
        cover: j['cover'] as String?,
        country: (j['country'] ?? 'PK') as String,
        level: _i(j['level']),
        locked: j['locked'] == true,
        online: _i(j['online']),
        owner: AppUser.fromJson(j['owner'] as Map<String, dynamic>),
      );
}

class Seat {
  final int no;
  final bool locked;
  final bool muted;
  final AppUser? user;
  /// who turned the mic off: 'self' or 'admin' (null when the mic is on)
  final String? mutedBy;
  Seat({required this.no, required this.locked, required this.muted, this.user, this.mutedBy});
  bool get mutedByAdmin => muted && mutedBy == 'admin';
  factory Seat.fromJson(Map<String, dynamic> j) => Seat(
        no: _i(j['no']),
        locked: j['locked'] == true,
        muted: j['muted'] == true,
        mutedBy: j['mutedBy'] as String?,
        user: j['user'] == null ? null : AppUser.fromJson(j['user'] as Map<String, dynamic>),
      );
}

class Gift {
  final String id;
  final String name;
  final int price;
  final String type;
  /// gift panel tab: hot | love | royal | lucky
  final String tab;
  Gift({required this.id, required this.name, required this.price, required this.type, this.tab = 'hot'});
  factory Gift.fromJson(Map<String, dynamic> j) => Gift(
        id: j['id'] as String,
        name: j['name'] as String,
        price: _i(j['price']),
        type: j['type'] as String,
        tab: (j['tab'] as String?) ?? (j['type'] == 'big' ? 'royal' : j['type'] == 'lucky' ? 'lucky' : 'hot'),
      );
}

/// One line in the room chat area.
class RoomLine {
  final String kind; // chat | system | enter | gift | dice
  final String text;
  final AppUser? user;
  RoomLine(this.kind, this.text, {this.user});
}

int asInt(dynamic v) => _i(v);
