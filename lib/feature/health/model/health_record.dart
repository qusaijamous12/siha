enum RecordKind { condition, medicine }

class HealthRecord {
  const HealthRecord({
    required this.id,
    required this.kind,
    required this.name,
    this.details = '',
    this.reminder,
    this.isSample = false,
    this.completedDays = const {},
  });

  final String id;
  final RecordKind kind;
  final String name;
  final String details;
  final DailyReminder? reminder;
  final bool isSample;
  final Set<String> completedDays;
}

class DailyReminder {
  const DailyReminder({required this.minuteOfDay, this.action = ''});

  final int minuteOfDay;
  final String action;

  DateTime on(DateTime day) => DateTime(
    day.year,
    day.month,
    day.day,
    minuteOfDay ~/ 60,
    minuteOfDay % 60,
  );
}

enum ReminderStatus { upcoming, due, done }

class ScheduledTask {
  const ScheduledTask(this.record, this.time, this.status);

  final HealthRecord record;
  final DateTime time;
  final ReminderStatus status;
}

String reminderDay(DateTime date) => '${date.year}-${date.month}-${date.day}';
