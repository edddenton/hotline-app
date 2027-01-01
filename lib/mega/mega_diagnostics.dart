import 'dart:async';
import 'dart:io';

import '../app_version.dart';
import 'mega_models.dart';

/// In-memory MEGA API trace that never stores credential or session values.
class MegaDiagnostics {
  MegaDiagnostics({this.maxEvents = 200});

  final int maxEvents;
  final List<String> _events = [];

  void add(String event) {
    _events.add(redactMegaSecrets(event));
    if (_events.length > maxEvents) {
      _events.removeAt(0);
    }
  }

  void clear() => _events.clear();

  String dump() {
    final buffer = StringBuffer()
      ..writeln('Hotline ${HotlineVersion.label}')
      ..writeln('MEGA API diagnostics')
      ..writeln(
        'No email, password, keys, or session values are included.',
      );
    if (_events.isEmpty) {
      buffer.writeln('No API calls recorded yet.');
    } else {
      for (var i = 0; i < _events.length; i++) {
        buffer.writeln('${i + 1}. ${redactMegaSecrets(_events[i])}');
      }
    }
    return buffer.toString();
  }
}

/// Removes session ids and key material from text that may reach the log or UI.
String redactMegaSecrets(String text) {
  var redacted = text.replaceAllMapped(
    RegExp(
      r'([?&](?:sid|csid|sek|uh|k)=)[^&\s]+',
      caseSensitive: false,
    ),
    (match) => '${match[1]}redacted',
  );
  redacted = redacted.replaceAllMapped(
    RegExp(
      r'\b(sid|csid|sek|masterKey|session)\s*[:=]\s*[^,\s]+',
      caseSensitive: false,
    ),
    (match) => '${match[1]}=redacted',
  );
  return redacted;
}

/// Connection drops that are safe to retry. Auth failures are not included.
bool isTransientNetworkError(Object error) {
  if (error is SocketException ||
      error is HttpException ||
      error is HandshakeException ||
      error is TimeoutException) {
    return true;
  }
  if (error is MegaException && error.retryable) {
    return true;
  }
  final text = error.toString().toLowerCase();
  return text.contains('connection abort') ||
      text.contains('connection reset') ||
      text.contains('connection closed') ||
      text.contains('timed out') ||
      text.contains('timeout');
}

/// Describes a MEGA payload using types, keys, lengths, and error codes only.
String summarizeMegaPayload(dynamic payload) {
  if (payload is int) {
    return 'int $payload';
  }
  if (payload is String) {
    return 'string len=${payload.length}';
  }
  if (payload is List) {
    return 'list len=${payload.length}';
  }
  if (payload is Map) {
    final keys = payload.keys.map((key) => key.toString()).toList()..sort();
    final lengths = <String>[];
    for (final key in keys) {
      final value = payload[key];
      if (value is String) {
        lengths.add('$key:${value.length}');
      } else if (value is List) {
        lengths.add('$key:list${value.length}');
      }
    }
    final lengthText = lengths.isEmpty ? '' : ' lengths=[${lengths.join(', ')}]';
    return 'map keys=[${keys.join(', ')}]$lengthText';
  }
  if (payload == null) {
    return 'null';
  }
  return payload.runtimeType.toString();
}

String summarizeMegaResponse(dynamic decoded) {
  if (decoded is List) {
    if (decoded.isEmpty) {
      return 'list len=0';
    }
    return 'list len=${decoded.length} first=${summarizeMegaPayload(decoded.first)}';
  }
  return summarizeMegaPayload(decoded);
}

List<String> sortedKeys(Map<dynamic, dynamic> map) {
  final keys = map.keys.map((key) => key.toString()).toList()..sort();
  return keys;
}
