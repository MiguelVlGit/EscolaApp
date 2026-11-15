import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/attendance_record.dart';
import '../utils/formatters.dart';
import '../theme/app_theme.dart';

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
    final isOvertime = record.type == AttendanceType.overtime;
    final hours = record.hours;
    final notes = record.notes;

    final color = isOvertime ? AppColors.brand : AppColors.danger;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            isOvertime ? Icons.more_time : Icons.person_off_outlined,
            color: color,
            size: 22,
          ),
        ),
        title: Text(
          record.type.label,
          style: const TextStyle(
            color: AppColors.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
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
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: hours == null
                ? AppColors.divider
                : color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(9999),
          ),
          child: Text(
            hours == null
                ? 'Sem horas'
                : '${isOvertime ? '+' : '−'}${formatHours(hours)}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: hours == null ? AppColors.muted : color,
            ),
          ),
        ),
      ),
    );
  }
}
