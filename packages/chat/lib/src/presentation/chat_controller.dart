import 'package:flutter/foundation.dart';

import '../composition.dart';
import '../domain/entities/circle_message.dart';

class ChatController extends ChangeNotifier {
  ChatController(this._useCases, {required this.careRecipientId});

  final ChatUseCases _useCases;
  final String careRecipientId;

  List<CircleMessage> messages = const [];
  bool loading = false;
  bool sending = false;

  /// La dernière erreur à montrer, une phrase en français.
  String? error;

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();

    final res = await _useCases.listMessages(careRecipientId: careRecipientId);
    res.when(ok: (items) => messages = items, err: (e) => error = e.message);

    loading = false;
    notifyListeners();
  }

  /// Renvoie vrai quand le message est parti : l'écran vide alors son champ.
  Future<bool> send(String body) async {
    sending = true;
    error = null;
    notifyListeners();

    final res = await _useCases.sendMessage(careRecipientId: careRecipientId, body: body);
    var sent = false;
    res.when(
      ok: (message) {
        messages = [...messages, message];
        sent = true;
      },
      err: (e) => error = e.message,
    );

    sending = false;
    notifyListeners();
    return sent;
  }
}
