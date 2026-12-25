import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/care_widgets.dart';
import '../../auth/model/account.dart';
import '../../chat/view/messages_view.dart';
import '../../profile/view/profile_view.dart';

class DoctorWorkspace extends StatelessWidget {
  const DoctorWorkspace(this.account, {super.key});

  final Account account;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('doctor_workspace'.tr)),
    body: SafeArea(top: false, child: ProfileView(account)),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => openPage(
        context,
        Scaffold(
          appBar: AppBar(),
          body: const SafeArea(top: false, child: MessagesView()),
        ),
      ),
      icon: const Icon(Icons.chat_bubble_outline_rounded),
      label: Text('messages'.tr),
    ),
  );
}
