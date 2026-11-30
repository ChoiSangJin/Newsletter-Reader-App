import 'package:material_ui/material_ui.dart';

import '../data/naver_imap_service.dart';

String userError(Object error) => error is MailFailure
    ? error.message
    : '요청을 완료할 수 없습니다. 잠시 후 다시 시도해 주세요.';

void showMessage(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(content: Text(message)));
}
