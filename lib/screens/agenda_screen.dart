import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../api/api_exception.dart';
import '../models/attendance_record.dart';
import '../models/schedule_slot.dart';
import '../models/school_class.dart';
import '../models/user.dart';
import '../services/agenda_service.dart';
import '../utils/formatters.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/record_tile.dart';
import '../widgets/status_views.dart';
import 'entry_form_screen.dart';
import 'slot_form_screen.dart';

/// The daily agenda: the week's slots for the selected day, plus whatever was
/// logged on that date.
class AgendaScreen extends StatefulWidget {
  final AgendaService agenda;
  final User user;
  final Widget action;

  const AgendaScreen({
    super.key,
    required this.agenda,
    required this.user,
    required this.action,
  });

  @override
  State<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends State<AgendaScreen> {
  DateTime _selected = dateOnly(DateTime.now());

  List<ScheduleSlot> _slots = const [];
  List<SchoolClass> _classes = const [];
  List<AttendanceRecord> _records = const [];
  bool _loading = true;
  String? _error;

  /// Discards responses from an older load, e.g. when flipping weeks quickly.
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
    final weekStart = startOfWeek(_selected);
    final weekEnd = DateTime(
      weekStart.year,
      weekStart.month,
      weekStart.day + 6,
    );
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        widget.agenda.getSlots(),
        widget.agenda.getClasses(),
        widget.agenda.getRecords(weekStart, weekEnd),
      ]);
      if (!mounted || loadId != _loadId) return;
      setState(() {
        _slots = results[0] as List<ScheduleSlot>;
        _classes = results[1] as List<SchoolClass>;
        _records = results[2] as List<AttendanceRecord>;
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

  void _select(DateTime date) {
    final sameWeek = isSameDay(startOfWeek(date), startOfWeek(_selected));
    setState(() => _selected = date);
    if (!sameWeek) _load();
  }

  void _shiftWeek(int weeks) {
    _select(
      DateTime(_selected.year, _selected.month, _selected.day + 7 * weeks),
    );
  }

  List<ScheduleSlot> _slotsOn(DateTime date) {
    return _slots.where((slot) => slot.weekday == date.weekday).toList();
  }

  String _className(String classId) {
    for (final schoolClass in _classes) {
      if (schoolClass.id == classId) return schoolClass.name;
    }
    return 'Turma removida';
  }

  Future<void> _openSlotForm({ScheduleSlot? slot}) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => SlotFormScreen(
          agenda: widget.agenda,
          classes: _classes,
          slot: slot,
          initialWeekday: _selected.weekday,
        ),
      ),
    );
  }

  Future<void> _openEntryForm({
    AttendanceRecord? record,
    AttendanceType? type,
    double? hours,
    String? notes,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => EntryFormScreen(
          agenda: widget.agenda,
          record: record,
          initialDate: _selected,
          initialType: type,
          initialHours: hours,
          initialNotes: notes,
        ),
      ),
    );
  }

  Future<void> _deleteSlot(ScheduleSlot slot) async {
    final confirmed = await confirmDelete(
      context,
      title: 'Excluir horário?',
      message:
          '${_className(slot.classId)}, ${weekdayNames[slot.weekday]} das '
          '${formatTime(slot.start)} às ${formatTime(slot.end)}. '
          'O horário sai da agenda de todas as semanas.',
    );
    if (!confirmed || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.agenda.deleteSlot(slot);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _showSlotActions(ScheduleSlot slot) {
    final name = _className(slot.classId);
    final range = '${formatTime(slot.start)} às ${formatTime(slot.end)}';
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        void run(VoidCallback action) {
          Navigator.of(sheetContext).pop();
          action();
        }

        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(title: Text(name), subtitle: Text(range)),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.person_off_outlined),
                  title: const Text('Lançar falta neste horário'),
                  onTap: () => run(
                    () => _openEntryForm(
                      type: AttendanceType.absence,
                      hours: slot.hours,
                      notes: '$name, $range',
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.more_time),
                  title: const Text('Lançar hora extra'),
                  onTap: () => run(
                    () => _openEntryForm(
                      type: AttendanceType.overtime,
                      notes: name,
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Ajustar horário'),
                  onTap: () => run(() => _openSlotForm(slot: slot)),
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Excluir horário'),
                  onTap: () => run(() => _deleteSlot(slot)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showAddActions() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        void run(VoidCallback action) {
          Navigator.of(sheetContext).pop();
          action();
        }

        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.more_time),
                  title: const Text('Lançar hora extra'),
                  onTap: () => run(
                    () => _openEntryForm(type: AttendanceType.overtime),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.person_off_outlined),
                  title: const Text('Lançar falta'),
                  onTap: () => run(
                    () => _openEntryForm(type: AttendanceType.absence),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.event_available_outlined),
                  title: const Text('Novo horário na agenda'),
                  onTap: () => run(_openSlotForm),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = dateOnly(DateTime.now());

    return Scaffold(
      appBar: AppBar(
        title: const Text('Minha agenda'),
        actions: [
          if (!isSameDay(_selected, today))
            TextButton(
              onPressed: () => _select(today),
              child: const Text('Hoje'),
            ),
          widget.action,
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        tooltip: 'Adicionar',
        onPressed: _showAddActions,
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          _WeekStrip(
            selected: _selected,
            today: today,
            slots: _slots,
            onSelect: _select,
            onShiftWeek: _shiftWeek,
          ),
          const Divider(height: 1),
          Expanded(child: _buildDay()),
        ],
      ),
    );
  }

  Widget _buildDay() {
    if (_error != null) {
      return ErrorView(message: _error!, onRetry: _load);
    }
    if (_loading && _slots.isEmpty && _records.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final slots = _slotsOn(_selected);
    final records = _records
        .where((record) => isSameDay(record.date, _selected))
        .toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          _DayHeader(date: _selected, slots: slots),
          const SizedBox(height: 12),
          if (slots.isEmpty)
            EmptyView(
              icon: Icons.event_busy_outlined,
              message: 'Nenhum horário para ${weekdayNames[_selected.weekday]}.',
            ),
          for (final slot in slots)
            _SlotCard(
              slot: slot,
              className: _className(slot.classId),
              isNow: _isHappeningNow(slot),
              onTap: () => _showSlotActions(slot),
            ),
          if (records.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Lançamentos do dia',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            for (final record in records)
              RecordTile(
                record: record,
                onTap: () => _openEntryForm(record: record),
              ),
          ],
        ],
      ),
    );
  }

  bool _isHappeningNow(ScheduleSlot slot) {
    final now = DateTime.now();
    if (!isSameDay(_selected, now)) return false;
    final minutes = now.hour * 60 + now.minute;
    return minutes >= slot.startMinutes && minutes < slot.endMinutes;
  }
}

class _WeekStrip extends StatelessWidget {
  final DateTime selected;
  final DateTime today;
  final List<ScheduleSlot> slots;
  final ValueChanged<DateTime> onSelect;
  final ValueChanged<int> onShiftWeek;

  const _WeekStrip({
    required this.selected,
    required this.today,
    required this.slots,
    required this.onSelect,
    required this.onShiftWeek,
  });

  @override
  Widget build(BuildContext context) {
    final monday = startOfWeek(selected);

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Semana anterior',
                icon: const Icon(Icons.chevron_left),
                onPressed: () => onShiftWeek(-1),
              ),
              Expanded(
                child: Text(
                  DateFormat('MMMM y', 'pt_BR').format(selected),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              IconButton(
                tooltip: 'Próxima semana',
                icon: const Icon(Icons.chevron_right),
                onPressed: () => onShiftWeek(1),
              ),
            ],
          ),
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: _DayCell(
                    date: DateTime(monday.year, monday.month, monday.day + i),
                    selected: selected,
                    today: today,
                    hasSlots: slots.any((slot) => slot.weekday == i + 1),
                    onSelect: onSelect,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  final DateTime date;
  final DateTime selected;
  final DateTime today;
  final bool hasSlots;
  final ValueChanged<DateTime> onSelect;

  const _DayCell({
    required this.date,
    required this.selected,
    required this.today,
    required this.hasSlots,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isSelected = isSameDay(date, selected);
    final isToday = isSameDay(date, today);
    final foreground = isSelected
        ? colors.onPrimary
        : isToday
            ? colors.primary
            : colors.onSurface;

    return Semantics(
      selected: isSelected,
      button: true,
      label: DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(date),
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onSelect(date),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: isSelected ? colors.primary : null,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Text(
                weekdayShortNames[date.weekday]!,
                style: TextStyle(fontSize: 12, color: foreground),
              ),
              const SizedBox(height: 2),
              Text(
                '${date.day}',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: isToday || isSelected
                      ? FontWeight.bold
                      : FontWeight.normal,
                  color: foreground,
                ),
              ),
              const SizedBox(height: 2),
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hasSlots ? foreground : Colors.transparent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  final DateTime date;
  final List<ScheduleSlot> slots;

  const _DayHeader({required this.date, required this.slots});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = slots.fold<double>(0, (sum, slot) => sum + slot.hours);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(
            '${weekdayNames[date.weekday]}, '
            '${DateFormat("d 'de' MMMM", 'pt_BR').format(date)}',
            style: theme.textTheme.titleMedium,
          ),
        ),
        if (slots.isNotEmpty)
          Text(
            '${formatHours(total)} previstas',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

class _SlotCard extends StatelessWidget {
  final ScheduleSlot slot;
  final String className;
  final bool isNow;
  final VoidCallback onTap;

  const _SlotCard({
    required this.slot,
    required this.className,
    required this.isNow,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final observation = slot.observation;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: isNow ? colors.primaryContainer : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 56,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatTime(slot.start),
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      formatTime(slot.end),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(className, style: theme.textTheme.titleMedium),
                    if (observation != null && observation.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          observation,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        formatHours(slot.hours),
                        slot.isFixed ? 'Fixo' : 'Temporário',
                        if (isNow) 'Agora',
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.more_vert, color: colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
