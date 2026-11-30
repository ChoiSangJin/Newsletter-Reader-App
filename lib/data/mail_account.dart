import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class MailCredentials {
  MailCredentials({required String email, required this.appPassword})
    : email = email.trim().toLowerCase();

  final String email;
  final String appPassword;

  bool get isValid =>
      RegExp(r'^[^@\s]+@naver\.com$').hasMatch(email) && appPassword.isNotEmpty;
}

class StoredMailAccount {
  const StoredMailAccount(this.id, this.credentials);

  final String id;
  final MailCredentials credentials;
}

class MailAccountStore {
  const MailAccountStore([this._storage = const FlutterSecureStorage()]);

  static const _key = 'naver_mail_account_v1';
  final FlutterSecureStorage _storage;

  Future<StoredMailAccount?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    return StoredMailAccount(
      data['id'] as String,
      MailCredentials(
        email: data['email'] as String,
        appPassword: data['appPassword'] as String,
      ),
    );
  }

  Future<StoredMailAccount> save(MailCredentials credentials) async {
    final previous = await read();
    final random = Random.secure();
    final id = previous != null && previous.credentials.email == credentials.email
        ? previous.id
        : base64UrlEncode(List.generate(18, (_) => random.nextInt(256)));
    final account = StoredMailAccount(id, credentials);
    await _storage.write(
      key: _key,
      value: jsonEncode({
        'id': account.id,
        'email': credentials.email,
        'appPassword': credentials.appPassword,
      }),
    );
    return account;
  }

  Future<void> clear() => _storage.delete(key: _key);
}
