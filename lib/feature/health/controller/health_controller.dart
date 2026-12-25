import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../../../core/network/care_gateway.dart';
import '../../auth/model/account.dart';
import '../../auth/controller/auth_controller.dart';
import '../model/health_record.dart';

class HealthController extends GetxController with WidgetsBindingObserver {
  HealthController(this._gateway, this._auth, this._now);

  final CareGateway Function(Account) _gateway;
  final AuthController _auth;
  final DateTime Function() _now;

  final records = <HealthRecord>[].obs;
  final tasks = <ScheduledTask>[].obs;
  final _dismissed = <String>{};
  final foregroundAlert = Rxn<ScheduledTask>();

  late final Worker _session;
  Timer? _clock;
  DateTime? _day;
  StreamSubscription<List<HealthRecord>>? _recordsSubscription;
  final error = RxnString();

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _session = ever(_auth.account, (_) {
      _dismissed.clear();
      final account = _auth.account.value;
      _recordsSubscription?.cancel();
      error.value = null;
      records.clear();
      _refreshTasks();
      if (account == null || account.role == AccountRole.doctor) {
        _clock?.cancel();
        return;
      }
      _recordsSubscription = _gateway(account)
          .watchHealthRecords(account)
          .listen((entries) {
            records.assignAll(entries);
            _refreshTasks();
          }, onError: (Object _) => error.value = 'care_load_error');
      _startClock();
    });
  }

  void _startClock() {
    _clock?.cancel();
    const minute = Duration.microsecondsPerMinute;
    final elapsed = _now().microsecondsSinceEpoch % minute;
    _clock = Timer(Duration(microseconds: minute - elapsed), () {
      _refreshTasks();
      _startClock();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _auth.account.value?.role == AccountRole.user) {
      _refreshTasks();
      _startClock();
    }
  }

  void _refreshTasks() {
    final now = _now();
    final day = DateTime(now.year, now.month, now.day);
    if (_day != day) {
      _day = day;
      _dismissed.clear();
    }

    final schedule = <ScheduledTask>[];
    for (final record in records) {
      final reminder = record.reminder;
      if (reminder == null) continue;
      final time = reminder.on(day);
      final status = record.completedDays.contains(reminderDay(day))
          ? ReminderStatus.done
          : time.isAfter(now)
          ? ReminderStatus.upcoming
          : ReminderStatus.due;
      schedule.add(ScheduledTask(record, time, status));
    }
    schedule.sort((a, b) => a.time.compareTo(b.time));
    tasks.assignAll(schedule);
    foregroundAlert.value = schedule.firstWhereOrNull(
      (task) =>
          task.status == ReminderStatus.due &&
          !_dismissed.contains(task.record.id),
    );
  }

  void dismissAlert(ScheduledTask task) {
    _dismissed.add(task.record.id);
    _refreshTasks();
  }

  Future<bool> saveRecord({
    required RecordKind kind,
    required String name,
    required String details,
    DailyReminder? reminder,
    HealthRecord? previous,
  }) => _write((gateway, account) {
    final record = HealthRecord(
      id: previous?.id ?? gateway.newRecordId(account),
      kind: kind,
      name: name.trim(),
      details: details.trim(),
      reminder: reminder,
    );
    _dismissed.remove(record.id);
    return gateway.saveHealthRecord(account, record);
  });

  Future<bool> deleteRecord(HealthRecord record) => _write(
    (gateway, account) => gateway.deleteHealthRecord(account, record.id),
  );

  Future<bool> toggleTask(ScheduledTask task) async {
    final now = _now();
    if (reminderDay(now) != reminderDay(task.time)) {
      _refreshTasks();
      return false;
    }
    return _write(
      (gateway, account) => gateway.setCompleted(
        account,
        task.record.id,
        now,
        task.status != ReminderStatus.done,
      ),
    );
  }

  Future<bool> _write(
    Future<void> Function(CareGateway gateway, Account account) action,
  ) async {
    final account = _auth.account.value;
    if (account == null || account.role != AccountRole.user) return false;
    error.value = null;
    try {
      await action(_gateway(account), account);
      return !isClosed && _auth.account.value == account;
    } on Exception {
      if (!isClosed && _auth.account.value == account) {
        error.value = 'care_save_error';
      }
      return false;
    }
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.dispose();
    _recordsSubscription?.cancel();
    _clock?.cancel();
    super.onClose();
  }
}
