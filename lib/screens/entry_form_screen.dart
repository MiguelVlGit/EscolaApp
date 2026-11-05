import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../api/api_exception.dart';
import '../models/attendance_record.dart';
import '../services/agenda_service.dart';
import '../utils/formatters.dart';
import '../widgets/confirm_dialog.dart';

/// Creates or edits an overtime/absence entry.
class EntryFormScreen extends StatefulWidget {
  final AgendaService agenda;
  final AttendanceRecord? record;
  final DateTime initialDate;
  final AttendanceType? initialType;
  final double? initialHours;
  final String? initialNotes;

  const EntryFormScreen({
    super.key,
    required this.agenda,
    required this.initialDate,
    this.record,
    this.initialType,
    this.initialHours,
    this.initialNotes,
  });

  @override
  State<EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends State<EntryFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _hours;
  late final TextEditingController _notes;
  late DateTime _date;
  late AttendanceType _type;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final record = widget.record;
    final hours = record?.hours ?? widget.initialHours;
    _hours = TextEditingController(
      text: hours == null ? '' : formatHours(hours),
    );
    _notes = TextEditingController(
      text: record?.notes ?? widget.initialNotes ?? '',
    );
    _date = record?.date ?? widget.initialDate;
    _type = record?.type ?? widget.initialType ?? AttendanceType.overtime;
  }

  @override
  void dispose() {
    _hours.dispose();
    _notes.dispose();
    super.dispose();
  }

  String? _validateHours(String? value) {
    final hours = parseHours(value ?? '');
    if (hours == null) return 'Informe as horas. Ex.: 2, 1,5 ou 1h30';
    if (hours <= 0) return 'Informe um valor maior que zero';
    if (hours > 24) return 'Informe no máximo 24 horas';
    return null;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 2),
    );
    if (picked != null) setState(() => _date = picked);
  }

  /// Runs a save or delete, closing the form on success.
  Future<void> _submit(Future<void> Function() action) async {
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      navigator.pop();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      if (mounted) setState(() => _saving = false);
    }
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    // The column has two decimal places.
    final hours = (parseHours(_hours.text)! * 100).round() / 100;
    final text = _notes.text.trim();
    final notes = text.isEmpty ? null : text;
    final record = widget.record;

    _submit(() {
      if (record == null) {
        return widget.agenda.createRecord(
          date: _date,
          type: _type,
          hours: hours,
          notes: notes,
        );
      }
      return widget.agenda.updateRecord(
        record,
        date: _date,
        type: _type,
        hours: hours,
        notes: notes,
      );
    });
  }

  Future<void> _delete() async {
    final confirmed = await confirmDelete(
      context,
      title: 'Excluir lançamento?',
      message: 'Esta ação não pode ser desfeita.',
    );
    if (!confirmed || !mounted) return;
    _submit(() => widget.agenda.deleteRecord(widget.record!));
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.record != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Editar lançamento' : 'Novo lançamento'),
        actions: [
          if (isEditing)
            IconButton(
              tooltip: 'Excluir',
              icon: const Icon(Icons.delete_outline),
              onPressed: _saving ? null : _delete,
            ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SegmentedButton<AttendanceType>(
                segments: [
                  for (final type in AttendanceType.values)
                    ButtonSegment(value: type, label: Text(type.label)),
                ],
                selected: {_type},
                onSelectionChanged: (selection) {
                  setState(() => _type = selection.first);
                },
              ),
              const SizedBox(height: 16),
              InkWell(
                onTap: _pickDate,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Data',
                    prefixIcon: Icon(Icons.event_outlined),
                    border: OutlineInputBorder(),
                  ),
                  child: Text(
                    DateFormat("EEE, d 'de' MMMM 'de' y", 'pt_BR')
                        .format(_date),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _hours,
                decoration: const InputDecoration(
                  labelText: 'Horas',
                  hintText: 'Ex.: 2, 1,5 ou 1h30',
                  prefixIcon: Icon(Icons.schedule),
                  border: OutlineInputBorder(),
                ),
                validator: _validateHours,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _notes,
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
              const SizedBox(height: 8),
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
