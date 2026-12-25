import 'dart:async';

import '../../feature/auth/model/account.dart';
import '../../feature/chat/model/chat_message.dart';
import '../../feature/doctors/model/doctor.dart';
import '../../feature/health/model/health_record.dart';
import 'care_gateway.dart';

class DemoGateway implements CareGateway {
  DemoGateway(this._now) {
    final now = _now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1, 10);
    _visits[Account.demo.id] = [
      Appointment(doctor: _doctors.first, time: tomorrow),
    ];
    _chat[Account.demo.id] = {
      _doctors.first.id: [ChatMessage('chat_welcome', sentAt: now)],
    };
    setCompleted(Account.demo, 'morning', now, true);
  }

  final DateTime Function() _now;
  final _records = <String, Map<String, HealthRecord>>{
    Account.demo.id: {for (final record in _sampleRecords) record.id: record},
  };
  final _visits = <String, List<Appointment>>{};
  final _chat = <String, Map<String, List<ChatMessage>>>{};
  final _changes = StreamController<void>.broadcast();
  var _nextId = 0;

  void dispose() => _changes.close();

  Stream<T> _watch<T>(T Function() read) => Stream.multi((listener) {
    final subscription = _changes.stream.listen((_) => listener.add(read()));
    listener.onCancel = subscription.cancel;
    listener.add(read());
  });

  static const _sampleRecords = [
    HealthRecord(
      id: 'morning',
      kind: RecordKind.medicine,
      name: 'demo_med_1',
      details: 'dose_hint',
      reminder: DailyReminder(minuteOfDay: 480),
      isSample: true,
    ),
    HealthRecord(
      id: 'evening',
      kind: RecordKind.medicine,
      name: 'demo_med_2',
      details: 'dose_hint',
      reminder: DailyReminder(minuteOfDay: 1200),
      isSample: true,
    ),
  ];

  static const _doctors = [
    Doctor(
      id: 'lina',
      specialty: Specialty.family,
      initials: 'LH',
      arabicInitials: 'لح',
      slotMinutes: [600, 690, 840],
    ),
    Doctor(
      id: 'omar',
      specialty: Specialty.cardiology,
      initials: 'OK',
      arabicInitials: 'وع',
      slotMinutes: [570, 720, 930],
    ),
    Doctor(
      id: 'sara',
      specialty: Specialty.dermatology,
      initials: 'SN',
      arabicInitials: 'سن',
      slotMinutes: [630, 780, 960],
    ),
    Doctor(
      id: 'maya',
      specialty: Specialty.physiotherapy,
      initials: 'MA',
      arabicInitials: 'مع',
      slotMinutes: [540, 660, 870],
    ),
  ];

  @override
  Stream<List<HealthRecord>> watchHealthRecords(Account account) =>
      _watch(() => _records[account.id]?.values.toList() ?? []);

  @override
  String newRecordId(Account account) => 'record-${_nextId++}';

  @override
  Future<void> saveHealthRecord(Account account, HealthRecord record) async {
    final records = _records.putIfAbsent(account.id, () => {});
    final previous = records[record.id];
    records[record.id] = HealthRecord(
      id: record.id,
      kind: record.kind,
      name: record.name,
      details: record.details,
      reminder: record.reminder,
      completedDays:
          previous?.reminder?.minuteOfDay == record.reminder?.minuteOfDay &&
              previous?.reminder?.action == record.reminder?.action
          ? previous?.completedDays ?? const {}
          : const {},
    );
    _changes.add(null);
  }

  @override
  Future<void> deleteHealthRecord(Account account, String recordId) async {
    _records[account.id]?.remove(recordId);
    _changes.add(null);
  }

  @override
  Future<void> setCompleted(
    Account account,
    String recordId,
    DateTime day,
    bool done,
  ) async {
    final records = _records[account.id];
    final record = records?[recordId];
    if (record == null) return;
    final days = record.completedDays.toSet();
    if (done) {
      days.add(reminderDay(day));
    } else {
      days.remove(reminderDay(day));
    }
    records![recordId] = HealthRecord(
      id: record.id,
      kind: record.kind,
      name: record.name,
      details: record.details,
      reminder: record.reminder,
      isSample: record.isSample,
      completedDays: days,
    );
    _changes.add(null);
  }

  @override
  Stream<List<Doctor>> watchDoctors() => Stream.value(_doctors);

  @override
  Stream<List<Appointment>> watchAppointments(Account account) =>
      _watch(() => List.of(_visits[account.id] ?? []));

  @override
  Stream<Set<DateTime>> watchBookedTimes(String doctorId, DateTime from) =>
      Stream.value(const {});

  @override
  Future<bool> book(Account account, Appointment appointment) async {
    final visits = _visits.putIfAbsent(account.id, () => []);
    if (visits.any(
      (visit) =>
          visit.doctor.id == appointment.doctor.id &&
          visit.time == appointment.time,
    )) {
      return false;
    }
    visits.add(appointment);
    _changes.add(null);
    return true;
  }

  @override
  Future<void> cancel(Account account, Appointment appointment) async {
    _visits[account.id]?.remove(appointment);
    _changes.add(null);
  }

  @override
  Stream<List<Conversation>> watchConversations(Account account) => _watch(
    () => [
      for (final entry
          in (_chat[account.id] ?? const <String, List<ChatMessage>>{}).entries)
        Conversation(
          id: entry.key,
          name: entry.key,
          lastMessage: entry.value.last,
        ),
    ],
  );

  @override
  Stream<List<ChatMessage>> watchMessages(Account account, String peerId) {
    final threads = _chat.putIfAbsent(account.id, () => {});
    threads.putIfAbsent(peerId, () {
      _changes.add(null);
      return [ChatMessage('chat_welcome', sentAt: _now())];
    });
    return _watch(() => List.of(threads[peerId]!));
  }

  @override
  Future<void> sendMessage(
    Account account,
    String peerId,
    String text,
    DateTime now,
  ) async {
    final threads = _chat.putIfAbsent(account.id, () => {});
    final messages = threads.putIfAbsent(
      peerId,
      () => [ChatMessage('chat_welcome', sentAt: now)],
    );
    messages.addAll([
      ChatMessage(text, fromPatient: true, sentAt: now),
      ChatMessage('chat_reply', sentAt: now),
    ]);
    _changes.add(null);
  }
}
