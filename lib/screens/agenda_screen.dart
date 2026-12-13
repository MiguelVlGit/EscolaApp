import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../api/api_exception.dart';
import '../models/attendance_record.dart';
import '../models/schedule_slot.dart';
import '../models/school_class.dart';
import '../models/user.dart';
import '../services/agenda_service.dart';
import '../theme/app_theme.dart';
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

  /// Weekdays (1 = Monday ... 7 = Sunday) to jump to in the current week,
  /// e.g. the day a tapped notification is about.
  final Stream<int>? focusWeekday;

  const AgendaScreen({
    super.key,
    required this.agenda,
    required this.user,
    required this.action,
    this.focusWeekday,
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

  StreamSubscription<int>? _focus;

  @override
  void initState() {
    super.initState();
    widget.agenda.addListener(_load);
    _focus = widget.focusWeekday?.listen(_showWeekday);
    _load();
  }

  @override
  void dispose() {
    _focus?.cancel();
    widget.agenda.removeListener(_load);
    super.dispose();
  }

  /// Selects that weekday in the current week (slots repeat every week).
  void _showWeekday(int weekday) {
    if (weekday < DateTime.monday || weekday > DateTime.sunday) return;
    final monday = startOfWeek(DateTime.now());
    _select(DateTime(monday.year, monday.month, monday.day + weekday - 1));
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
                ListTile(
                  leading: _ClassBadge(classId: slot.classId, name: name),
                  title: Text(
                    name,
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(range),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const _SheetIcon(
                    Icons.person_off_outlined,
                    color: AppColors.danger,
                  ),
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
                  leading: const _SheetIcon(
                    Icons.more_time,
                    color: AppColors.brand,
                  ),
                  title: const Text('Lançar hora extra'),
                  onTap: () => run(
                    () => _openEntryForm(
                      type: AttendanceType.overtime,
                      notes: name,
                    ),
                  ),
                ),
                ListTile(
                  leading: const _SheetIcon(
                    Icons.edit_outlined,
                    color: AppColors.ink,
                  ),
                  title: const Text('Ajustar horário'),
                  onTap: () => run(() => _openSlotForm(slot: slot)),
                ),
                ListTile(
                  iconColor: AppColors.danger,
                  textColor: AppColors.danger,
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
                  leading: const _SheetIcon(
                    Icons.more_time,
                    color: AppColors.brand,
                  ),
                  title: const Text('Lançar hora extra'),
                  onTap: () =>
                      run(() => _openEntryForm(type: AttendanceType.overtime)),
                ),
                ListTile(
                  leading: const _SheetIcon(
                    Icons.person_off_outlined,
                    color: AppColors.danger,
                  ),
                  title: const Text('Lançar falta'),
                  onTap: () =>
                      run(() => _openEntryForm(type: AttendanceType.absence)),
                ),
                ListTile(
                  leading: const _SheetIcon(
                    Icons.event_available_outlined,
                    color: AppColors.ink,
                  ),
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
            TextButton.icon(
              onPressed: () => _select(today),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              icon: const Icon(Icons.today, size: 18),
              label: const Text('Hoje'),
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
              message:
                  'Nenhum horário para ${weekdayNames[_selected.weekday]}.',
            ),
          for (final slot in slots)
            _SlotCard(
              slot: slot,
              className: _className(slot.classId),
              isNow: _isHappeningNow(slot),
              onTap: () => _showSlotActions(slot),
            ),
          if (records.isNotEmpty) ...[
            const SizedBox(height: 20),
            const _SectionTitle(
              icon: Icons.more_time,
              title: 'Lançamentos do dia',
            ),
            const SizedBox(height: 8),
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
    final month = DateFormat('MMMM y', 'pt_BR').format(selected);

    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Semana anterior',
                icon: const Icon(Icons.chevron_left),
                color: AppColors.muted,
                onPressed: () => onShiftWeek(-1),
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
                      '${month[0].toUpperCase()}${month.substring(1)}',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Próxima semana',
                icon: const Icon(Icons.chevron_right),
                color: AppColors.muted,
                onPressed: () => onShiftWeek(1),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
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
    final isSelected = isSameDay(date, selected);
    final isToday = isSameDay(date, today);
    final isWeekend = date.weekday >= DateTime.saturday;
    final foreground = isSelected
        ? Colors.white
        : isToday
        ? AppColors.brand
        : isWeekend
        ? AppColors.muted
        : AppColors.ink;

    return Semantics(
      selected: isSelected,
      button: true,
      label: DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(date),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => onSelect(date),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            // Active day looks like the active tab on the web grid.
            color: isSelected
                ? AppColors.ink
                : isToday
                ? AppColors.brandLight
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: isSelected
                ? const [
                    BoxShadow(
                      color: Color(0x1F0F172A),
                      blurRadius: 4,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: [
              Text(
                weekdayShortNames[date.weekday]!,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: isSelected
                      ? Colors.white70
                      : foreground.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${date.day}',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: isToday || isSelected
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: foreground,
                ),
              ),
              const SizedBox(height: 3),
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hasSlots
                      ? (isSelected ? Colors.white : AppColors.brand)
                      : Colors.transparent,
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
      children: [
        Expanded(
          child: Text(
            '${weekdayNames[date.weekday]}, '
            '${DateFormat("d 'de' MMMM", 'pt_BR').format(date)}',
            style: theme.textTheme.titleMedium?.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
        ),
        if (slots.isNotEmpty)
          _Pill(
            icon: Icons.schedule,
            label: '${formatHours(total)} previstas',
            background: AppColors.brandLight,
            foreground: AppColors.brand,
          ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String title;

  const _SectionTitle({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.muted),
        const SizedBox(width: 6),
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(color: AppColors.text, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _SheetIcon extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _SheetIcon(this.icon, {required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, size: 20, color: color),
    );
  }
}

/// Round initial in the class colour, like a teacher pill on the web grid.
class _ClassBadge extends StatelessWidget {
  final String classId;
  final String name;

  const _ClassBadge({required this.classId, required this.name});

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    return CircleAvatar(
      backgroundColor: AppColors.pastelFor(classId),
      foregroundColor: AppColors.accentFor(classId),
      child: trimmed.isEmpty
          ? const Icon(Icons.groups)
          : Text(
              trimmed.characters.first.toUpperCase(),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData? icon;
  final String label;
  final Color background;
  final Color foreground;

  const _Pill({
    this.icon,
    required this.label,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: foreground,
            ),
          ),
        ],
      ),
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
    final observation = slot.observation;
    final pastel = AppColors.pastelFor(slot.classId);
    final accent = AppColors.accentFor(slot.classId);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isNow ? AppColors.brand : AppColors.border,
          width: isNow ? 1.5 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Fixed slots get the dark edge the web grid uses.
                Container(
                  width: slot.isFixed ? 4 : 3,
                  color: slot.isFixed ? AppColors.ink : accent,
                ),
                Container(
                  width: 68,
                  color: pastel,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        formatTime(slot.start),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 10,
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        color: accent.withValues(alpha: 0.4),
                      ),
                      Text(
                        formatTime(slot.end),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: accent.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          className,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: AppColors.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (observation != null && observation.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              observation,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _Pill(
                              icon: Icons.schedule,
                              label: formatHours(slot.hours),
                              background: AppColors.divider,
                              foreground: AppColors.text,
                            ),
                            if (slot.isFixed)
                              const _Pill(
                                label: '📌 Fixo',
                                background: AppColors.divider,
                                foreground: AppColors.ink,
                              )
                            else
                              const _Pill(
                                label: 'Temporário',
                                background: AppColors.divider,
                                foreground: AppColors.muted,
                              ),
                            if (isNow)
                              const _Pill(
                                icon: Icons.circle,
                                label: 'Agora',
                                background: AppColors.brand,
                                foreground: Colors.white,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(right: 4),
                  child: Icon(Icons.more_vert, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
