enum Specialty { family, cardiology, dermatology, physiotherapy }

class Doctor {
  const Doctor({
    required this.id,
    required this.specialty,
    required this.initials,
    required this.arabicInitials,
    required this.slotMinutes,
    this.slotsAreUtc = false,
    this.name,
    this.clinic,
    this.bio,
  });

  final String id;
  final Specialty specialty;
  final String initials;
  final String arabicInitials;
  final List<int> slotMinutes;
  final bool slotsAreUtc;

  final String? name;
  final String? clinic;
  final String? bio;

  String get clinicKey => '${id}_clinic';
  String get bioKey => '${id}_bio';
}

class Appointment {
  const Appointment({
    required this.doctor,
    required this.time,
    this.patientName,
  });

  final Doctor doctor;
  final DateTime time;
  final String? patientName;
}
