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
  Future<MegaSession?> read() async {
    final session = _session;
    if (session != null && !session.isCurrent) {
      _session = null;
      return null;
    }
    return session;
  }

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

  static const _key = 'hotline.session.v2';
  static const _legacyKey = 'hotline.session.v1';
  final FlutterSecureStorage _storage;

  @override
  Future<MegaSession?> read() async {
    await _storage.delete(key: _legacyKey);
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      final session = decoded is Map<String, dynamic>
          ? MegaSession.fromJson(decoded)
          : decoded is Map
          ? MegaSession.fromJson(
              decoded.map((key, value) => MapEntry(key.toString(), value)),
            )
          : null;
      if (session == null || !session.isCurrent) {
        await clear();
        return null;
      }
      return session;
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
