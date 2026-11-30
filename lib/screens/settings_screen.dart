import 'package:material_ui/material_ui.dart';

import '../core/reader_theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    required this.mailbox,
    required this.enabled,
    required this.onChangeMailbox,
    required this.onClear,
    required this.onLogout,
    super.key,
  });

  final String mailbox;
  final bool enabled;
  final VoidCallback onChangeMailbox;
  final VoidCallback onClear;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Card(
        color: surface,
        elevation: 0,
        child: ListTile(
          leading: const Icon(Icons.folder_outlined),
          title: const Text('연동 메일함 변경'),
          subtitle: Text(mailbox),
          trailing: const Icon(Icons.chevron_right),
          onTap: enabled ? onChangeMailbox : null,
        ),
      ),
      Card(
        color: surface,
        elevation: 0,
        child: ListTile(
          leading: const Icon(Icons.cleaning_services_outlined),
          title: const Text('로컬 캐시 초기화'),
          trailing: const Icon(Icons.chevron_right),
          onTap: enabled ? onClear : null,
        ),
      ),
      Card(
        color: surface,
        elevation: 0,
        child: ListTile(
          leading: const Icon(Icons.logout),
          title: const Text('로그아웃'),
          trailing: const Icon(Icons.chevron_right),
          onTap: enabled ? onLogout : null,
        ),
      ),
    ],
  );
}

Future<bool> confirmSettingsAction(BuildContext context, String title, String details) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(details),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(title)),
        ],
      ),
    ) ?? false;

Future<String?> showMailboxChooser(BuildContext context, List<String> boxes, String current) =>
    showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('메일함 변경'),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text('메일함을 변경하면 현재 기기의 읽음 상태와 북마크가 초기화됩니다.'),
          ),
          if (boxes.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('선택할 수 있는 메일함이 없습니다.'),
            ),
          for (final box in boxes)
            SimpleDialogOption(
              onPressed: box == current ? null : () => Navigator.of(context).pop(box),
              child: Text(box == current ? '$box (현재)' : box),
            ),
        ],
      ),
    );
