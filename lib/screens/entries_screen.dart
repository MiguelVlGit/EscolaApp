import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../api/api_exception.dart';
import '../models/attendance_record.dart';
import '../services/agenda_service.dart';
import '../theme/app_theme.dart';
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

  String _monthLabel() {
    final label = DateFormat('MMMM y', 'pt_BR').format(_month);
    return '${label[0].toUpperCase()}${label.substring(1)}';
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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Mês anterior',
                  icon: const Icon(Icons.chevron_left),
                  color: AppColors.muted,
                  onPressed: () => _shiftMonth(-1),
                ),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.calendar_month_outlined,
                        size: 18,
                        color: AppColors.brand,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _monthLabel(),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Próximo mês',
                  icon: const Icon(Icons.chevron_right),
                  color: AppColors.muted,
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
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          _Summary(
            overtime: _total(AttendanceType.overtime),
            absence: _total(AttendanceType.absence),
          ),
          const SizedBox(height: 16),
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
    final isZero = balance.abs() < 0.005;
    final sign = isZero
        ? ''
        : balance > 0
        ? '+'
        : '−';

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _SummaryValue(
                icon: Icons.more_time,
                label: 'Extras',
                value: formatHours(overtime),
                color: AppColors.brand,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SummaryValue(
                icon: Icons.person_off_outlined,
                label: 'Faltas',
                value: formatHours(absence),
                color: AppColors.danger,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: AppColors.ink,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_outlined,
                color: Colors.white70,
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Saldo do mês',
                  style: TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text(
                '$sign${formatHours(balance)}',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: isZero
                      ? Colors.white
                      : balance > 0
                      ? const Color(0xFF86EFAC)
                      : const Color(0xFFFCA5A5),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SummaryValue extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _SummaryValue({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 20, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(label, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
