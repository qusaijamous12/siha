import 'dart:async';

import 'package:get/get.dart';

import '../../../core/network/care_gateway.dart';
import '../../auth/controller/auth_controller.dart';
import '../../auth/model/account.dart';
import '../model/doctor.dart';

class DoctorsController extends GetxController {
  DoctorsController(this._gateway, this._auth, this._now);

  final CareGateway Function(Account) _gateway;
  final AuthController _auth;
  final DateTime Function() _now;

  final doctors = <Doctor>[].obs;
  final visits = <Appointment>[].obs;
  final filter = Rxn<Specialty>();
  final query = ''.obs;
  final directoryError = RxnString();
  final appointmentsError = RxnString();
  late final Worker _session;
  StreamSubscription<List<Doctor>>? _directory;
  StreamSubscription<List<Appointment>>? _appointments;

  List<Doctor> get filteredDoctors {
    final term = query.value.trim().toLowerCase();
    final specialty = filter.value;
    return doctors.where((doctor) {
      final matches = [
        doctor.name ?? doctor.id.tr,
        doctor.specialty.name.tr,
        doctor.clinic ?? doctor.clinicKey.tr,
      ].any((value) => value.toLowerCase().contains(term));
      return matches && (specialty == null || doctor.specialty == specialty);
    }).toList();
  }

  List<Appointment> get upcoming =>
      visits.where((visit) => visit.time.isAfter(_now())).toList();

  List<DateTime> get bookingDays {
    final now = _now();
    return List.generate(
      7,
      (index) => DateTime(now.year, now.month, now.day + index + 1),
    );
  }

  List<DateTime> availableTimes(
    Doctor doctor,
    DateTime date,
    Set<DateTime> booked,
  ) {
    final currentVisits = visits.toList();
    final next = DateTime(date.year, date.month, date.day + 1);
    final times = <DateTime>[];
    for (final minute in doctor.slotMinutes) {
      if (!doctor.slotsAreUtc) {
        times.add(
          DateTime(date.year, date.month, date.day, minute ~/ 60, minute % 60),
        );
        continue;
      }
      // The configured times repeat daily in UTC. Display slots on the
      // device's calendar day, including days with a daylight-saving change.
      final utc = date.toUtc();
      final start = DateTime.utc(utc.year, utc.month, utc.day, 0, minute);
      for (
        var time = start;
        time.isBefore(next);
        time = time.add(const Duration(days: 1))
      ) {
        if (!time.isBefore(date)) times.add(time.toLocal());
      }
    }
    return times
        .where(
          (time) =>
              time.isAfter(_now()) &&
              !booked.contains(time) &&
              !currentVisits.any(
                (visit) => visit.doctor.id == doctor.id && visit.time == time,
              ),
        )
        .toList()
      ..sort();
  }

  @override
  void onInit() {
    super.onInit();
    _session = ever(_auth.account, (account) {
      _directory?.cancel();
      _appointments?.cancel();
      filter.value = null;
      query.value = '';
      directoryError.value = null;
      appointmentsError.value = null;
      doctors.clear();
      visits.clear();
      if (account == null) return;
      final gateway = _gateway(account);
      if (account.role == AccountRole.user) {
        _directory = gateway.watchDoctors().listen(
          doctors.assignAll,
          onError: (Object _) => directoryError.value = 'care_load_error',
        );
      }
      _appointments = gateway
          .watchAppointments(account)
          .listen(
            (entries) => visits.assignAll(
              entries..sort((a, b) => a.time.compareTo(b.time)),
            ),
            onError: (Object _) => appointmentsError.value = 'care_load_error',
          );
    });
  }

  Stream<Set<DateTime>> watchBookedTimes(Doctor doctor) {
    final account = _auth.account.value;
    return account == null
        ? Stream.value(const {})
        : _gateway(account).watchBookedTimes(doctor.id, bookingDays.first);
  }

  Future<bool> book(Doctor doctor, DateTime time) async {
    final account = _auth.account.value;
    if (account == null || account.role != AccountRole.user) return false;
    return _gateway(account)
        .book(account, Appointment(doctor: doctor, time: time));
  }

  Future<void> cancel(Appointment appointment) async {
    final account = _auth.account.value;
    if (account != null) await _gateway(account).cancel(account, appointment);
  }

  @override
  void onClose() {
    _session.dispose();
    _directory?.cancel();
    _appointments?.cancel();
    super.onClose();
  }
}
