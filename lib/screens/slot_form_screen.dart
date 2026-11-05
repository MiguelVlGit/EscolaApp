import 'package:flutter/material.dart';

import '../api/api_exception.dart';
import '../models/schedule_slot.dart';
import '../models/school_class.dart';
import '../services/agenda_service.dart';
import '../utils/formatters.dart';

/// Creates or adjusts a weekly slot in the agenda.
class SlotFormScreen extends StatefulWidget {
  final AgendaService agenda;
  final List<SchoolClass> classes;
  final ScheduleSlot? slot;
  final int initialWeekday;

  const SlotFormScreen({
    super.key,
    required this.agenda,
    required this.classes,
    required this.initialWeekday,
    this.slot,
  });

  @override
  State<SlotFormScreen> createState() => _SlotFormScreenState();
}

class _SlotFormScreenState extends State<SlotFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _observation;
  String? _classId;
  late int _weekday;
  late TimeOfDay _start;
  late TimeOfDay _end;
  late bool _isFixed;
  String? _timeError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final slot = widget.slot;
    _observation = TextEditingController(text: slot?.observation ?? '');
    // The class may have been deleted; the dropdown then asks for a new one.
    final classExists = widget.classes.any((c) => c.id == slot?.classId);
    _classId = classExists ? slot?.classId : null;
    _weekday = slot?.weekday ?? widget.initialWeekday;
    _start = slot?.start ?? const TimeOfDay(hour: 8, minute: 0);
    _end = slot?.end ?? const TimeOfDay(hour: 9, minute: 0);
    _isFixed = slot?.isFixed ?? true;
  }

  @override
  void dispose() {
    _observation.dispose();
    super.dispose();
  }

  Future<void> _pickTime({required bool isStart}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _start : _end,
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _start = picked;
      } else {
        _end = picked;
      }
      _timeError = null;
    });
  }

  Future<void> _save() async {
    final validForm = _formKey.currentState?.validate() ?? false;
    final startMinutes = _start.hour * 60 + _start.minute;
    final endMinutes = _end.hour * 60 + _end.minute;
    final validTimes = endMinutes > startMinutes;
    setState(() {
      _timeError = validTimes ? null : 'O fim precisa ser depois do início.';
    });
    if (!validForm || !validTimes) return;

    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final observation = _observation.text.trim();
    try {
      await widget.agenda.saveSlot(
        original: widget.slot,
        classId: _classId!,
        weekday: _weekday,
        start: _start,
        end: _end,
        isFixed: _isFixed,
        observation: observation.isEmpty ? null : observation,
      );
      navigator.pop();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.slot == null ? 'Novo horário' : 'Ajustar horário'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              DropdownButtonFormField<String>(
                initialValue: _classId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Turma',
                  prefixIcon: Icon(Icons.groups_outlined),
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final schoolClass in widget.classes)
                    DropdownMenuItem(
                      value: schoolClass.id,
                      child: Text(schoolClass.name),
                    ),
                ],
                onChanged: (value) => setState(() => _classId = value),
                validator: (value) => value == null ? 'Escolha a turma' : null,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: _weekday,
                decoration: const InputDecoration(
                  labelText: 'Dia da semana',
                  prefixIcon: Icon(Icons.today_outlined),
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final entry in weekdayNames.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: (value) => setState(() => _weekday = value!),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _TimeField(
                      label: 'Início',
                      time: _start,
                      hasError: _timeError != null,
                      onTap: () => _pickTime(isStart: true),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _TimeField(
                      label: 'Fim',
                      time: _end,
                      hasError: _timeError != null,
                      onTap: () => _pickTime(isStart: false),
                    ),
                  ),
                ],
              ),
              if (_timeError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8, left: 12),
                  child: Text(
                    _timeError!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _observation,
                maxLength: 255,
                maxLines: 3,
                minLines: 1,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Observação (opcional)',
                  prefixIcon: Icon(Icons.notes),
                  border: OutlineInputBorder(),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Horário fixo'),
                subtitle: const Text(
                  'Temporários podem ser removidos quando a grade é limpa '
                  'no sistema web.',
                ),
                value: _isFixed,
                onChanged: (value) => setState(() => _isFixed = value),
              ),
              const SizedBox(height: 8),
              Text(
                'A alteração vale para todas as semanas. Para registrar algo '
                'de um único dia, use um lançamento.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: Text(_saving ? 'Salvando...' : 'Salvar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TimeField extends StatelessWidget {
  final String label;
  final TimeOfDay time;
  final bool hasError;
  final VoidCallback onTap;

  const _TimeField({
    required this.label,
    required this.time,
    required this.hasError,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;

    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.schedule),
          border: const OutlineInputBorder(),
          enabledBorder: hasError
              ? OutlineInputBorder(borderSide: BorderSide(color: errorColor))
              : null,
        ),
        child: Text(formatTime(time)),
      ),
    );
  }
}
