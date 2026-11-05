import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../api/api_exception.dart';
import '../models/attendance_record.dart';
import '../services/agenda_service.dart';
import '../utils/formatters.dart';
import '../widgets/record_tile.dart';
import '../widgets/status_views.dart';
import 'entry_form_screen.dart';

/// Overtime and absences logged in a month, with the month's balance.
class EntriesScreen extends StatefulWidget {
  final AgendaService agenda;
  final Widget action;

  const EntriesScreen({super.key, required this.agenda, required this.action});

  @override
  State<EntriesScreen> createState() => _EntriesScreenState();
}

class _EntriesScreenState extends State<EntriesScreen> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  List<AttendanceRecord> _records = const [];
  bool _loading = true;
  String? _error;
  int _loadId = 0;

  @override
  void initState() {
    super.initState();
    widget.agenda.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.agenda.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final loadId = ++_loadId;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final records = await widget.agenda.getRecords(
        _month,
        DateTime(_month.year, _month.month + 1, 0),
      );
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _records = records.reversed.toList();
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  void _shiftMonth(int months) {
    setState(() {
      _month = DateTime(_month.year, _month.month + months);
      _records = const [];
    });
    _load();
  }

  double _total(AttendanceType type) {
    return _records
        .where((record) => record.type == type)
        .fold(0, (sum, record) => sum + (record.hours ?? 0));
  }

  void _openForm({AttendanceRecord? record}) {
    final now = DateTime.now();
    final isCurrentMonth = _month.year == now.year && _month.month == now.month;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => EntryFormScreen(
          agenda: widget.agenda,
          record: record,
          initialDate: isCurrentMonth ? dateOnly(now) : _month,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Lançamentos'),
        actions: [widget.action],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        tooltip: 'Novo lançamento',
        onPressed: _openForm,
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Mês anterior',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _shiftMonth(-1),
                ),
                Expanded(
                  child: Text(
                    DateFormat('MMMM y', 'pt_BR').format(_month),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  tooltip: 'Próximo mês',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => _shiftMonth(1),
                ),
              ],
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return ErrorView(message: _error!, onRetry: _load);
    }
    if (_loading && _records.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
        children: [
          _Summary(
            overtime: _total(AttendanceType.overtime),
            absence: _total(AttendanceType.absence),
          ),
          const SizedBox(height: 8),
          if (_records.isEmpty)
            const EmptyView(
              icon: Icons.more_time_outlined,
              message: 'Nenhum lançamento neste mês.',
            ),
          for (final record in _records)
            RecordTile(
              record: record,
              showDate: true,
              onTap: () => _openForm(record: record),
            ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  final double overtime;
  final double absence;

  const _Summary({required this.overtime, required this.absence});

  @override
  Widget build(BuildContext context) {
    final balance = overtime - absence;
    final sign = balance.abs() < 0.005
        ? ''
        : balance > 0
            ? '+'
            : '−';

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          children: [
            _SummaryValue(label: 'Extras', value: formatHours(overtime)),
            _SummaryValue(label: 'Faltas', value: formatHours(absence)),
            _SummaryValue(
              label: 'Saldo do mês',
              value: '$sign${formatHours(balance)}',
              emphasized: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryValue extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasized;

  const _SummaryValue({
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: emphasized ? FontWeight.bold : null,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
