import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/care_widgets.dart';
import '../../auth/controller/auth_controller.dart';
import '../../doctors/controller/doctors_controller.dart';
import '../../doctors/view/doctor_widgets.dart';
import '../controller/chat_controller.dart';
import 'conversation_view.dart';

class MessagesView extends StatelessWidget {
  const MessagesView({super.key, this.onFindDoctor});

  final VoidCallback? onFindDoctor;

  @override
  Widget build(BuildContext context) {
    final chat = Get.find<ChatController>();
    final doctors = Get.find<DoctorsController>();
    final demo = Get.find<AuthController>().account.value?.isDemo ?? false;
    return Obx(() {
      final threads = chat.conversations.toList();
      final directory = doctors.doctors.toList();
      return CareList(
        children: [
          PageIntro('messages'.tr, 'chat_intro'.tr),
          const SizedBox(height: 18),
          if (chat.error.value case final error?)
            Text(error.tr)
          else if (threads.isEmpty)
            EmptyCard(
              Icons.chat_bubble_outline_rounded,
              (onFindDoctor == null ? 'empty_doctor_chat' : 'empty_chat').tr,
              action: onFindDoctor == null ? null : 'find_doctor'.tr,
              onTap: onFindDoctor,
            ),
          for (final thread in threads)
            Builder(
              builder: (context) {
                final doctor = directory.firstWhereOrNull(
                  (doctor) => doctor.id == thread.id,
                );
                final name = demo ? thread.name.tr : thread.name;
                final text = thread.lastMessage.text;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: CareCard(
                    onTap: () => openPage(
                      context,
                      ConversationView(
                        peerId: thread.id,
                        name: name,
                        doctor: doctor,
                      ),
                    ),
                    child: Row(
                      children: [
                        if (doctor == null)
                          const CareIcon(Icons.person_outline_rounded, size: 48)
                        else
                          DoctorAvatar(doctor, size: 48),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                demo && !thread.lastMessage.fromPatient
                                    ? text.tr
                                    : text,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 7),
                        const Icon(
                          Icons.arrow_forward_rounded,
                          color: AppColors.green,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      );
    });
  }
}
