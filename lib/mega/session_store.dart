import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'mega_models.dart';

abstract class SessionStore {
  Future<MegaSession?> read();
  Future<void> write(MegaSession session);
  Future<void> clear();
}

class MemorySessionStore implements SessionStore {
  MegaSession? _session;

  @override
  Future<MegaSession?> read() async => _session;

  @override
  Future<void> write(MegaSession session) async {
    _session = session;
  }

  @override
  Future<void> clear() async {
    _session = null;
  }
}

class SecureSessionStore implements SessionStore {
  SecureSessionStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'hotline.session.v1';
  final FlutterSecureStorage _storage;

  @override
  Future<MegaSession?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return MegaSession.fromJson(decoded);
      }
      if (decoded is Map) {
        return MegaSession.fromJson(
          decoded.map((key, value) => MapEntry(key.toString(), value)),
        );
      }
    } catch (_) {
      await clear();
    }
    return null;
  }

  @override
  Future<void> write(MegaSession session) {
    return _storage.write(key: _key, value: jsonEncode(session.toJson()));
  }

  @override
  Future<void> clear() {
    return _storage.delete(key: _key);
  }
}
