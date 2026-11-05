import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/attendance_record.dart';
import '../utils/formatters.dart';

class RecordTile extends StatelessWidget {
  final AttendanceRecord record;
  final bool showDate;
  final VoidCallback onTap;

  const RecordTile({
    super.key,
    required this.record,
    required this.onTap,
    this.showDate = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isOvertime = record.type == AttendanceType.overtime;
    final hours = record.hours;
    final notes = record.notes;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: Icon(
          isOvertime ? Icons.more_time : Icons.person_off_outlined,
          color: isOvertime ? colors.primary : colors.error,
        ),
        title: Text(record.type.label),
        subtitle: showDate || (notes != null && notes.isNotEmpty)
            ? Text(
                [
                  if (showDate)
                    DateFormat("EEE, d 'de' MMM", 'pt_BR').format(record.date),
                  if (notes != null && notes.isNotEmpty) notes,
                ].join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              )
            : null,
        trailing: Text(
          hours == null
              ? 'Sem horas'
              : '${isOvertime ? '+' : '−'}${formatHours(hours)}',
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ),
    );
  }
}
