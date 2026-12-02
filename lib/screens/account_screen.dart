import 'package:material_ui/material_ui.dart';

import '../core/reader_theme.dart';
import '../core/ui_messages.dart';
import '../data/article.dart';
import '../data/mail_account.dart';
import '../data/newsletter_repository.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({
    required this.repository,
    required this.onConnected,
    super.key,
  });

  final NewsletterRepository repository;
  final ValueChanged<String> onConnected;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  MailCredentials? _verified;
  List<String> _mailboxes = const [];
  String? _mailbox;
  Future<List<Article>>? _preview;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _resetVerification(String _) {
    if (_verified == null && _error == null) return;
    setState(() {
      _verified = null;
      _mailboxes = const [];
      _mailbox = null;
      _preview = null;
      _error = null;
    });
  }

  Future<void> _verify() async {
    if (!_form.currentState!.validate()) return;
    final credentials = MailCredentials(
      email: _email.text,
      appPassword: _password.text.trim().replaceAll(RegExp(r'\s+'), ''),
    );
    setState(() {
      _busy = true;
      _verified = null;
      _mailboxes = const [];
      _mailbox = null;
      _preview = null;
      _error = null;
    });
    try {
      final boxes = await widget.repository.testConnection(credentials);
      if (!mounted) return;
      setState(() {
        _verified = boxes.isEmpty ? null : credentials;
        _mailboxes = boxes;
        _error = boxes.isEmpty ? '선택할 수 있는 메일함이 없습니다.' : null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = userError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _selectMailbox(String? mailbox) {
    final credentials = _verified;
    setState(() {
      _mailbox = mailbox;
      _error = null;
      _preview = credentials == null || mailbox == null
          ? null
          : widget.repository.previewMailbox(credentials, mailbox);
    });
  }

  Future<void> _connect() async {
    final credentials = _verified;
    final mailbox = _mailbox;
    if (credentials == null || mailbox == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.configure(credentials, mailbox);
      if (mounted) widget.onConnected(mailbox);
    } catch (error) {
      if (mounted) setState(() => _error = userError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
              child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: CircleAvatar(
                          radius: 29,
                          backgroundColor: accent,
                          foregroundColor: paper,
                          child: Icon(Icons.mark_email_unread_outlined),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text('편지숲', style: style.displaySmall?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Text('네이버 메일함 연결', style: style.titleLarge),
                      const SizedBox(height: 12),
                      const Text(
                        '1. 네이버 메일 환경설정에서 IMAP/SMTP를 사용으로 바꾸세요.\n'
                        '2. 네이버 2단계 인증에서 앱 비밀번호를 발급해 입력하세요.\n'
                        '3. 가져올 메일함을 선택하고 최근 메일을 확인하세요.',
                        style: TextStyle(color: mutedInk, height: 1.55),
                      ),
                      const SizedBox(height: 24),
                      TextFormField(
                        controller: _email,
                        enabled: !_busy,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        decoration: const InputDecoration(labelText: '네이버 이메일 주소', hintText: 'example@naver.com'),
                        onChanged: _resetVerification,
                        validator: (value) => MailCredentials(
                          email: value ?? '',
                          appPassword: 'validation',
                        ).isValid ? null : '네이버 이메일 주소를 입력해 주세요.',
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _password,
                        enabled: !_busy,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(labelText: '애플리케이션 비밀번호'),
                        onChanged: _resetVerification,
                        validator: (value) => (value ?? '').trim().isEmpty
                            ? '애플리케이션 비밀번호를 입력해 주세요.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _busy ? null : _verify,
                        child: const Text('연결 테스트 및 메일함 불러오기'),
                      ),
                      if (_busy) const LinearProgressIndicator(),
                      if (_error case final error?)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                              TextButton(
                                onPressed: _busy ? null : _verified == null ? _verify : _connect,
                                child: const Text('다시 시도'),
                              ),
                            ],
                          ),
                        ),
                      if (_verified != null) ...[
                        const SizedBox(height: 20),
                        const Text('선택한 메일함의 메일을 가져옵니다.'),
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String>(
                          key: ValueKey(_mailboxes),
                          initialValue: _mailbox,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: '메일함'),
                          items: [
                            for (final box in _mailboxes)
                              DropdownMenuItem(value: box, child: Text(box, overflow: TextOverflow.ellipsis)),
                          ],
                          onChanged: _busy ? null : _selectMailbox,
                        ),
                        const SizedBox(height: 10),
                        if (_preview != null)
                          FutureBuilder<List<Article>>(
                            key: ValueKey(_mailbox),
                            future: _preview,
                            builder: (context, snapshot) {
                              if (snapshot.connectionState != ConnectionState.done) {
                                return const LinearProgressIndicator();
                              }
                              if (snapshot.hasError) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(userError(snapshot.error!)),
                                    TextButton(
                                      onPressed: () => _selectMailbox(_mailbox),
                                      child: const Text('미리보기 다시 시도'),
                                    ),
                                  ],
                                );
                              }
                              final articles = snapshot.data ?? const <Article>[];
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(articles.isEmpty ? '이 메일함은 비어 있습니다.' : '최근 메일 미리보기'),
                                  for (final article in articles)
                                    ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(article.subject, maxLines: 1, overflow: TextOverflow.ellipsis),
                                      subtitle: Text(article.senderName, maxLines: 1, overflow: TextOverflow.ellipsis),
                                    ),
                                  FilledButton(
                                    onPressed: _busy ? null : _connect,
                                    child: const Text('이 메일함으로 시작'),
                                  ),
                                ],
                              );
                            },
                          ),
                      ],
                    ],
                  ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
