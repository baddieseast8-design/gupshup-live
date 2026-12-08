import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/room_controller.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fx.dart';
import 'explore_screen.dart';
import 'home_screen.dart';
import 'me_screen.dart';
import 'messages_screen.dart';
import 'moments_screen.dart';
import 'room_screen.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final room = context.watch<RoomController>();
    final pages = [const HomeScreen(), const ExploreScreen(), const MomentsScreen(), const MessagesScreen(), const MeScreen()];
    return Scaffold(
      body: Stack(children: [
        IndexedStack(index: _tab, children: pages),
        if (room.rid != null)
          Positioned(
            right: 0,
            bottom: 16,
            child: GestureDetector(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RoomScreen())),
              child: Container(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                decoration: const BoxDecoration(color: AppColors.raised, borderRadius: BorderRadius.horizontal(left: Radius.circular(30)), border: Border(left: BorderSide(color: AppColors.zari, width: 2))),
                child: Row(children: [
                  const LiveBars(),
                  const SizedBox(width: 8),
                  ConstrainedBox(constraints: const BoxConstraints(maxWidth: 170), child: Text((room.room['title'] ?? '') as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
                  IconButton(
                    tooltip: 'Room chhorein',
                    icon: const Icon(Icons.close),
                    onPressed: () => room.close(),
                  ),
                ]),
              ),
            ),
          ),
      ]),
      bottomNavigationBar: NavigationBar(
        backgroundColor: AppColors.surface2,
        indicatorColor: const Color(0x33F2B544),
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          const NavigationDestination(icon: Icon(Icons.explore_outlined), selectedIcon: Icon(Icons.explore), label: 'Explore'),
          const NavigationDestination(icon: Icon(Icons.camera_outlined), selectedIcon: Icon(Icons.camera), label: 'Moments'),
          NavigationDestination(
            icon: Badge(isLabelVisible: s.unread > 0, label: Text('${s.unread}'), child: const Icon(Icons.chat_bubble_outline)),
            selectedIcon: const Icon(Icons.chat_bubble),
            label: 'Messages',
          ),
          const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Me'),
        ],
      ),
    );
  }
}

/// Open a room by rid, asking for a password if needed.
Future<void> openRoom(BuildContext context, int rid, {bool locked = false}) async {
  final ctrl = context.read<RoomController>();
  String? password;
  if (locked && ctrl.rid != rid) {
    password = await showDialog<String>(
      context: context,
      builder: (c) {
        final t = TextEditingController();
        return AlertDialog(
          title: const Text('Room locked hai'),
          content: TextField(controller: t, obscureText: true, decoration: const InputDecoration(hintText: 'Password')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(c, t.text), child: const Text('Enter')),
          ],
        );
      },
    );
    if (password == null) return;
  }
  if (!context.mounted) return;
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RoomScreen()));
  await ctrl.open(rid, password: password);
  if (ctrl.error != null && context.mounted) toast(context, ctrl.error!);
}
