import 'dart:async';

import 'package:flutter/material.dart';

import '../api/agenda_api.dart';
import '../api/api_client.dart';
import '../models/user.dart';
import '../services/agenda_service.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import 'agenda_screen.dart';
import 'entries_screen.dart';

class HomeScreen extends StatefulWidget {
  final User user;
  final ApiClient client;
  final VoidCallback onLogout;

  const HomeScreen({
    super.key,
    required this.user,
    required this.client,
    required this.onLogout,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final AgendaService _agenda = AgendaService(
    AgendaApi(widget.client),
    userId: widget.user.id,
  );
  int _tab = 0;
  final _subscriptions = <StreamSubscription<void>>[];

  /// Weekday to show in the agenda, from a tapped notification.
  final _focusWeekday = StreamController<int>.broadcast();

  @override
  void initState() {
    super.initState();
    final notifications = NotificationService.instance;
    notifications.register(widget.client);
    _subscriptions
      ..add(notifications.agendaChanged.listen((_) => _agenda.refresh()))
      ..add(
        notifications.opened.listen((weekday) {
          setState(() => _tab = 0);
          if (weekday != null) _focusWeekday.add(weekday);
        }),
      );
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _focusWeekday.close();
    _agenda.dispose();
    super.dispose();
  }

  /// The device is unregistered first, while the session is still valid.
  Future<void> _logout() async {
    await NotificationService.instance.unregister(widget.client);
    widget.onLogout();
  }

  @override
  Widget build(BuildContext context) {
    final account = _AccountMenu(user: widget.user, onLogout: _logout);

    return Scaffold(
      // Both tabs stay alive so the selected day and month survive switching.
      body: IndexedStack(
        index: _tab,
        children: [
          AgendaScreen(
            agenda: _agenda,
            user: widget.user,
            action: account,
            focusWeekday: _focusWeekday.stream,
          ),
          EntriesScreen(agenda: _agenda, action: account),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (index) => setState(() => _tab = index),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.calendar_today_outlined),
              selectedIcon: Icon(Icons.calendar_today),
              label: 'Agenda',
            ),
            NavigationDestination(
              icon: Icon(Icons.more_time_outlined),
              selectedIcon: Icon(Icons.more_time),
              label: 'Lançamentos',
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountMenu extends StatelessWidget {
  final User user;
  final VoidCallback onLogout;

  const _AccountMenu({required this.user, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    final name = user.name.trim();
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: PopupMenuButton<void>(
        tooltip: 'Minha conta',
        offset: const Offset(0, 48),
        icon: CircleAvatar(
          radius: 16,
          backgroundColor: Colors.white,
          foregroundColor: AppColors.brand,
          child: Text(
            initial,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        itemBuilder: (context) => [
          PopupMenuItem(
            enabled: false,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(
                backgroundColor: AppColors.brandLight,
                foregroundColor: AppColors.brand,
                child: Icon(Icons.person),
              ),
              title: Text(
                user.name,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text('Matrícula ${user.registration}'),
            ),
          ),
          const PopupMenuDivider(),
          PopupMenuItem(
            onTap: onLogout,
            child: const ListTile(
              contentPadding: EdgeInsets.zero,
              iconColor: AppColors.danger,
              textColor: AppColors.danger,
              leading: Icon(Icons.logout),
              title: Text('Sair'),
            ),
          ),
        ],
      ),
    );
  }
}
