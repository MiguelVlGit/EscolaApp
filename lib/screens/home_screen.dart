import 'package:flutter/material.dart';

import '../api/agenda_api.dart';
import '../api/api_client.dart';
import '../models/user.dart';
import '../services/agenda_service.dart';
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

  @override
  void dispose() {
    _agenda.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = _AccountMenu(user: widget.user, onLogout: widget.onLogout);

    return Scaffold(
      // Both tabs stay alive so the selected day and month survive switching.
      body: IndexedStack(
        index: _tab,
        children: [
          AgendaScreen(agenda: _agenda, user: widget.user, action: account),
          EntriesScreen(agenda: _agenda, action: account),
        ],
      ),
      bottomNavigationBar: NavigationBar(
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
    );
  }
}

class _AccountMenu extends StatelessWidget {
  final User user;
  final VoidCallback onLogout;

  const _AccountMenu({required this.user, required this.onLogout});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<void>(
      tooltip: 'Minha conta',
      icon: const Icon(Icons.account_circle_outlined),
      itemBuilder: (context) => [
        PopupMenuItem(
          enabled: false,
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(user.name),
            subtitle: Text('Matrícula ${user.registration}'),
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          onTap: onLogout,
          child: const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.logout),
            title: Text('Sair'),
          ),
        ),
      ],
    );
  }
}
