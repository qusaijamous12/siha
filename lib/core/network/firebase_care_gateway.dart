import 'package:cloud_firestore/cloud_firestore.dart';

import '../../feature/auth/model/account.dart';
import '../../feature/chat/model/chat_message.dart';
import '../../feature/doctors/model/doctor.dart';
import '../../feature/health/model/health_record.dart';
import 'care_gateway.dart';

class FirebaseCareGateway implements CareGateway {
  FirebaseCareGateway(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _records(Account account) =>
      _db.collection('accounts').doc(account.id).collection('healthRecords');

  @override
  Stream<List<HealthRecord>> watchHealthRecords(Account account) =>
      _records(account).snapshots().map(
        (snapshot) => [
          for (final doc in snapshot.docs) _healthRecord(doc.id, doc.data()),
        ],
      );

  HealthRecord _healthRecord(String id, Map<String, dynamic> data) {
    final reminder = data['reminder'] as Map<String, dynamic>?;
    return HealthRecord(
      id: id,
      kind: RecordKind.values.byName(data['kind'] as String),
      name: data['name'] as String,
      details: data['details'] as String,
      reminder: reminder == null
          ? null
          : DailyReminder(
              minuteOfDay: reminder['minuteOfDay'] as int,
              action: reminder['action'] as String,
            ),
      completedDays: (data['completed'] as Map<String, dynamic>).keys.toSet(),
    );
  }

  @override
  String newRecordId(Account account) => _records(account).doc().id;

  @override
  Future<void> saveHealthRecord(Account account, HealthRecord record) async {
    final ref = _records(account).doc(record.id);
    final reminder = record.reminder;
    await _db.runTransaction((transaction) async {
      final current = (await transaction.get(ref)).data();
      final previous = current?['reminder'] as Map<String, dynamic>?;
      final sameReminder =
          previous?['minuteOfDay'] == reminder?.minuteOfDay &&
          previous?['action'] == reminder?.action;
      transaction.set(ref, {
        'kind': record.kind.name,
        'name': record.name,
        'details': record.details,
        'reminder': reminder == null
            ? null
            : {'minuteOfDay': reminder.minuteOfDay, 'action': reminder.action},
        'completed': sameReminder ? (current?['completed'] ?? {}) : {},
      });
    });
  }

  @override
  Future<void> deleteHealthRecord(Account account, String recordId) =>
      _records(account).doc(recordId).delete();

  @override
  Future<void> setCompleted(
    Account account,
    String recordId,
    DateTime day,
    bool done,
  ) => _records(account).doc(recordId).update({
    'completed.${reminderDay(day)}': done ? true : FieldValue.delete(),
  });

  CollectionReference<Map<String, dynamic>> get _doctors =>
      _db.collection('doctors');
  CollectionReference<Map<String, dynamic>> get _appointments =>
      _db.collection('appointments');
  CollectionReference<Map<String, dynamic>> get _threads =>
      _db.collection('threads');

  @override
  Stream<List<Doctor>> watchDoctors() => _doctors.snapshots().map(
    (snapshot) => [
      for (final doc in snapshot.docs)
        Doctor(
          id: doc.id,
          name: doc['name'] as String,
          clinic: doc['clinic'] as String,
          bio: doc['bio'] as String,
          specialty: Specialty.values.byName(doc['specialty'] as String),
          initials: _initials(doc['name'] as String),
          arabicInitials: _initials(doc['name'] as String),
          slotMinutes: List<int>.from(doc['slotMinutesUtc'] as List),
          slotsAreUtc: true,
        ),
    ],
  );

  String _initials(String name) => name
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .take(2)
      .map((word) => String.fromCharCode(word.runes.first))
      .join();

  String _participant(Account account) =>
      account.role == AccountRole.doctor ? 'doctorId' : 'patientId';

  @override
  Stream<List<Appointment>> watchAppointments(Account account) => _appointments
      .where(_participant(account), isEqualTo: account.id)
      .snapshots()
      .map(
        (snapshot) => [
          for (final doc in snapshot.docs)
            Appointment(
              time: (doc['time'] as Timestamp).toDate().toLocal(),
              patientName: account.role == AccountRole.doctor
                  ? doc['patientName'] as String
                  : null,
              doctor: Doctor(
                id: doc['doctorId'] as String,
                name: doc['doctorName'] as String,
                specialty: Specialty.values.byName(doc['specialty'] as String),
                initials: _initials(doc['doctorName'] as String),
                arabicInitials: _initials(doc['doctorName'] as String),
                slotMinutes: const [],
              ),
            ),
        ],
      );

  CollectionReference<Map<String, dynamic>> _slots(String doctorId) =>
      _doctors.doc(doctorId).collection('bookedSlots');

  String _minute(DateTime time) =>
      (time.millisecondsSinceEpoch ~/ 60000).toString();

  @override
  Stream<Set<DateTime>> watchBookedTimes(String doctorId, DateTime from) =>
      _slots(doctorId)
          .where('time', isGreaterThanOrEqualTo: Timestamp.fromDate(from))
          .snapshots()
          .map(
            (snapshot) => {
              for (final doc in snapshot.docs)
                (doc['time'] as Timestamp).toDate().toLocal(),
            },
          );

  @override
  Future<bool> book(Account account, Appointment appointment) {
    final doctor = appointment.doctor;
    final minute = _minute(appointment.time);
    final slot = _slots(doctor.id).doc(minute);
    final visit = _appointments.doc('${doctor.id}:$minute');
    final time = Timestamp.fromDate(appointment.time);
    return _db.runTransaction((transaction) async {
      if ((await transaction.get(slot)).exists) return false;
      transaction.set(slot, {'time': time});
      transaction.set(visit, {
        'doctorId': doctor.id,
        'doctorName': doctor.name,
        'specialty': doctor.specialty.name,
        'patientId': account.id,
        'patientName': account.name,
        'time': time,
      });
      return true;
    });
  }

  @override
  Future<void> cancel(Account account, Appointment appointment) async {
    final doctorId = appointment.doctor.id;
    final minute = _minute(appointment.time);
    final batch = _db.batch()
      ..delete(_appointments.doc('$doctorId:$minute'))
      ..delete(_slots(doctorId).doc(minute));
    await batch.commit();
  }

  DocumentReference<Map<String, dynamic>> _thread(
    Account account,
    String peerId,
  ) => _threads.doc(
    account.role == AccountRole.doctor
        ? '${account.id}:$peerId'
        : '$peerId:${account.id}',
  );

  ChatMessage _message(Map<String, dynamic> data) => ChatMessage(
    data['text'] as String,
    sentAt:
        (data['sentAt'] as Timestamp?)?.toDate().toLocal() ?? DateTime.now(),
    fromPatient: data['fromPatient'] as bool,
  );

  @override
  Stream<List<Conversation>> watchConversations(Account account) {
    final doctor = account.role == AccountRole.doctor;
    return _threads
        .where(_participant(account), isEqualTo: account.id)
        .snapshots()
        .map(
          (snapshot) => [
            for (final doc in snapshot.docs)
              Conversation(
                id: doc[doctor ? 'patientId' : 'doctorId'] as String,
                name: doc[doctor ? 'patientName' : 'doctorName'] as String,
                lastMessage: _message(
                  doc['lastMessage'] as Map<String, dynamic>,
                ),
              ),
          ],
        );
  }

  @override
  Stream<List<ChatMessage>> watchMessages(Account account, String peerId) =>
      _thread(account, peerId)
          .collection('messages')
          .orderBy('sentAt', descending: true)
          .limit(100)
          .snapshots()
          .map(
            (snapshot) => snapshot.docs.reversed
                .map((doc) => _message(doc.data()))
                .toList(),
          );

  @override
  Future<void> sendMessage(
    Account account,
    String peerId,
    String text,
    DateTime now,
  ) async {
    final thread = _thread(account, peerId);
    final message = thread.collection('messages').doc();
    final patient = account.role == AccountRole.user;
    final data = {
      'text': text,
      'fromPatient': patient,
      'sentAt': FieldValue.serverTimestamp(),
    };

    final batch = _db.batch()..set(message, data);
    if (patient) {
      final doctor = await _doctors.doc(peerId).get();
      batch.set(thread, {
        'doctorId': peerId,
        'doctorName': doctor['name'],
        'patientId': account.id,
        'patientName': account.name,
        'lastMessage': data,
        'lastMessageId': message.id,
      });
    } else {
      batch.update(thread, {'lastMessage': data, 'lastMessageId': message.id});
    }
    await batch.commit();
  }
}
