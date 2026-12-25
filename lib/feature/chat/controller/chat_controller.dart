import 'dart:async';

import 'package:get/get.dart';

import '../../../core/network/care_gateway.dart';
import '../../auth/controller/auth_controller.dart';
import '../../auth/model/account.dart';
import '../model/chat_message.dart';

class ChatController extends GetxController {
  ChatController(this._gateway, this._auth, this._now);

  final CareGateway Function(Account) _gateway;
  final AuthController _auth;
  final DateTime Function() _now;
  final conversations = <Conversation>[].obs;
  final error = RxnString();
  late final Worker _session;
  StreamSubscription<List<Conversation>>? _threads;

  @override
  void onInit() {
    super.onInit();
    _session = ever(_auth.account, (account) {
      _threads?.cancel();
      error.value = null;
      conversations.clear();
      if (account == null) return;
      _threads = _gateway(account)
          .watchConversations(account)
          .listen(
            (entries) => conversations.assignAll(
              entries..sort(
                (a, b) => b.lastMessage.sentAt.compareTo(a.lastMessage.sentAt),
              ),
            ),
            onError: (Object _) => error.value = 'care_load_error',
          );
    });
  }

  Stream<List<ChatMessage>> watchMessages(String peerId) {
    final account = _auth.account.value;
    return account == null
        ? Stream.value(const [])
        : _gateway(account).watchMessages(account, peerId);
  }

  Future<void> send(String peerId, String text) async {
    final account = _auth.account.value;
    if (account == null) return;
    await _gateway(account).sendMessage(account, peerId, text.trim(), _now());
  }

  @override
  void onClose() {
    _session.dispose();
    _threads?.cancel();
    super.onClose();
  }
}
