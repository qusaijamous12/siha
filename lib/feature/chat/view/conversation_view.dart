import 'package:material_ui/material_ui.dart';
import 'package:get/get.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/care_widgets.dart';
import '../../auth/controller/auth_controller.dart';
import '../../auth/model/account.dart';
import '../../doctors/model/doctor.dart';
import '../../doctors/view/doctor_widgets.dart';
import '../controller/chat_controller.dart';
import '../model/chat_message.dart';

class ConversationView extends StatefulWidget {
  const ConversationView({
    super.key,
    required this.peerId,
    required this.name,
    this.doctor,
  });

  final String peerId;
  final String name;
  final Doctor? doctor;

  @override
  State<ConversationView> createState() => _ConversationViewState();
}

class _ConversationViewState extends State<ConversationView> {
  final _draft = TextEditingController();
  late final _chat = Get.find<ChatController>();
  late final _messages = _chat.watchMessages(widget.peerId);
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = Get.find<AuthController>().account.value!;
    final demo = account.isDemo;
    final patient = account.role == AccountRole.user;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            if (widget.doctor case final doctor?)
              DoctorAvatar(doctor, size: 36)
            else
              const CareIcon(Icons.person_outline_rounded, size: 36),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                widget.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                if (demo)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: StatusPill(
                      'demo_chat'.tr,
                      background: AppColors.lilac,
                      color: AppColors.purple,
                    ),
                  ),
                Expanded(
                  child: Obx(() {
                    final started = _chat.conversations.any(
                      (thread) => thread.id == widget.peerId,
                    );
                    if (!demo && !started) return const SizedBox.shrink();
                    return StreamBuilder<List<ChatMessage>>(
                      stream: _messages,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return Center(child: Text('care_load_error'.tr));
                        }
                        final messages = snapshot.data ?? const <ChatMessage>[];
                        return ListView.builder(
                          reverse: true,
                          padding: const EdgeInsets.all(18),
                          itemCount: messages.length,
                          itemBuilder: (context, index) => _MessageBubble(
                            messages[messages.length - 1 - index],
                            patient: patient,
                            demo: demo,
                          ),
                        );
                      },
                    );
                  }),
                ),
                if (_error case final error?) Text(error.tr),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 12, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _draft,
                          textInputAction: TextInputAction.send,
                          textCapitalization: TextCapitalization.sentences,
                          onSubmitted: (_) => _send(),
                          maxLength: 2000,
                          decoration: InputDecoration(
                            hintText: 'message_hint'.tr,
                            counterText: '',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ValueListenableBuilder(
                        valueListenable: _draft,
                        builder: (context, value, _) => IconButton.filled(
                          tooltip: 'send'.tr,
                          onPressed: _sending || value.text.trim().isEmpty
                              ? null
                              : _send,
                          icon: const Icon(Icons.send_rounded),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _send() async {
    final text = _draft.text;
    if (_sending || text.trim().isEmpty) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await _chat.send(widget.peerId, text);
      if (mounted && _draft.text == text) _draft.clear();
    } on Exception {
      if (mounted) setState(() => _error = 'care_save_error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble(
    this.message, {
    required this.patient,
    required this.demo,
  });

  final bool patient;
  final bool demo;

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final ownMessage = patient == message.fromPatient;
    return Align(
      alignment: ownMessage
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: FractionallySizedBox(
        widthFactor: .82,
        alignment: ownMessage
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Align(
            alignment: ownMessage
                ? AlignmentDirectional.centerEnd
                : AlignmentDirectional.centerStart,
            child: Container(
              decoration: BoxDecoration(
                color: ownMessage ? AppColors.green : AppColors.surface,
                border: Border.all(
                  color: ownMessage ? AppColors.green : AppColors.line,
                ),
                borderRadius: BorderRadius.circular(17),
              ),
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    demo && !message.fromPatient
                        ? message.text.tr
                        : message.text,
                    style: TextStyle(
                      color: ownMessage ? AppColors.surface : AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    TimeOfDay.fromDateTime(message.sentAt).format(context),
                    style: TextStyle(
                      color: ownMessage ? AppColors.mint : AppColors.muted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
