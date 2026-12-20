import 'dart:async';

import 'package:flutter/material.dart';

import '../app/language.dart';
import '../components/profile_surface.dart';
import '../models/lostly_user.dart';
import '../screens/chat_list_screen.dart';
import '../screens/communities_screen.dart';
import '../screens/map_screen.dart';
import '../screens/profile_screen.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';

/// Vraća korisnika na početni ekran.
void goHome(BuildContext context) =>
    Navigator.of(context)
        .popUntil((route) => route.settings.name == '/home' || route.isFirst);

class ReportSuccessHomeAction extends StatelessWidget {
  const ReportSuccessHomeAction({super.key, this.foregroundColor});
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => goHome(context),
    style: TextButton.styleFrom(
      foregroundColor: foregroundColor,
      minimumSize: const Size.fromHeight(48),
    ),
    child: const LocalizedText('Nazad na početnu', 'Back to home'),
  );
}

/// Donja navigacija s brojem nepročitanih poruka; sama otvara ekrane.
class LostlyNavigation extends StatefulWidget {
  const LostlyNavigation({
    super.key,
    required this.selectedIndex,
    required this.user,
    required this.apiService,
    this.unreadMessages = 0,
    this.map,
    this.onReturn,
  });

  final int selectedIndex;
  final LostlyUser user;
  final LostlyApiService apiService;
  final int unreadMessages;

  /// Mapa s filterima trenutnog ekrana, umjesto obične mape.
  final Widget Function()? map;

  /// Poziva se kada se korisnik vrati s otvorenog ekrana.
  final VoidCallback? onReturn;

  @override
  State<LostlyNavigation> createState() => _LostlyNavigationState();
}

class _LostlyNavigationState extends State<LostlyNavigation> {
  int? _unread;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _check();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _check());
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    // Provjerava samo ekran koji je trenutno vidljiv.
    if (mounted &&
        _unread != null &&
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    try {
      final unread = await widget.apiService.getUnreadCount();
      if (!mounted) return;
      if (_unread != null &&
          unread > _unread! &&
          !widget.apiService.pushNotificationsActive &&
          widget.apiService.preferences.value.notifyMessages) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: LocalizedText(
              'Imate novu poruku.',
              'You have a new message.',
            ),
          ),
        );
      }
      setState(() => _unread = unread);
    } on LostlyApiException {
      // Sljedeća provjera pokušava ponovo.
    }
  }

  Future<void> _open(int index) async {
    if (index == 0) return goHome(context);
    if (index == widget.selectedIndex) return;
    final (user, api) = (widget.user, widget.apiService);
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => switch (index) {
          1 => widget.map?.call() ?? MapScreen(api: api, user: user),
          2 => CommunitiesScreen(user: user, api: api),
          3 => ChatListScreen(user: user, apiService: api),
          _ => ProfileScreen(user: user, apiService: api),
        },
      ),
    );
    if (mounted) widget.onReturn?.call();
  }

  Widget _chatIcon(IconData icon) => Badge.count(
    isLabelVisible: (_unread ?? widget.unreadMessages) > 0,
    count: _unread ?? widget.unreadMessages,
    maxCount: 99,
    backgroundColor: LostlyColors.lost,
    child: Icon(icon),
  );

  @override
  Widget build(BuildContext context) {
    final destinations = [
      (context.tr('Početna', 'Home'), Icons.home_outlined, Icons.home),
      (context.tr('Mapa', 'Map'), Icons.map_outlined, Icons.map),
      (
        context.tr('Zajednice', 'Communities'),
        Icons.groups_outlined,
        Icons.groups,
      ),
      (
        context.tr('Poruke', 'Messages'),
        Icons.chat_bubble_outline,
        Icons.chat_bubble,
      ),
      (context.tr('Profil', 'Profile'), Icons.person_outline, Icons.person),
    ];
    return Material(
      color: context.panelColor,
      elevation: 3,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 72,
          child: Row(
            children: [
              for (final (index, (label, icon, selectedIcon))
                  in destinations.indexed)
                Expanded(
                  child: _destination(
                    context,
                    index,
                    label,
                    icon,
                    selectedIcon,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _destination(
    BuildContext context,
    int index,
    String label,
    IconData icon,
    IconData selectedIcon,
  ) {
    final selected = index == widget.selectedIndex;
    final glyph = selected ? selectedIcon : icon;
    return Semantics(
      button: true,
      selected: selected,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: InkWell(
          onTap: () => _open(index),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  constraints: const BoxConstraints(maxWidth: 64),
                  width: double.infinity,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: ShapeDecoration(
                    shape: const StadiumBorder(),
                    color: selected
                        ? LostlyColors.signalSoft
                        : Colors.transparent,
                  ),
                  child: IconTheme(
                    data: IconThemeData(
                      color: selected
                          ? LostlyColors.graphite
                          : context.panelMuted,
                    ),
                    child: index == 3 ? _chatIcon(glyph) : Icon(glyph),
                  ),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 20,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: selected
                            ? context.panelText
                            : context.panelMuted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
