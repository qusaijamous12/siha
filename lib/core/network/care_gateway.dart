import '../../feature/auth/model/account.dart';
import '../../feature/chat/model/chat_message.dart';
import '../../feature/doctors/model/doctor.dart';
import '../../feature/health/model/health_record.dart';

abstract interface class CareGateway {
  Stream<List<HealthRecord>> watchHealthRecords(Account account);
  String newRecordId(Account account);
  Future<void> saveHealthRecord(Account account, HealthRecord record);
  Future<void> deleteHealthRecord(Account account, String recordId);
  Future<void> setCompleted(
    Account account,
    String recordId,
    DateTime day,
    bool done,
  );

  Stream<List<Doctor>> watchDoctors();
  Stream<List<Appointment>> watchAppointments(Account account);
  Stream<Set<DateTime>> watchBookedTimes(String doctorId, DateTime from);
  Future<bool> book(Account account, Appointment appointment);
  Future<void> cancel(Account account, Appointment appointment);

  Stream<List<Conversation>> watchConversations(Account account);
  Stream<List<ChatMessage>> watchMessages(Account account, String peerId);
  Future<void> sendMessage(
    Account account,
    String peerId,
    String text,
    DateTime now,
  );
}
