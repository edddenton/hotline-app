import '../app_version.dart';

/// In-memory MEGA API trace that never stores credential or session values.
class MegaDiagnostics {
  MegaDiagnostics({this.maxEvents = 200});

  final int maxEvents;
  final List<String> _events = [];

  void add(String event) {
    _events.add(event);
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
        buffer.writeln('${i + 1}. ${_events[i]}');
      }
    }
    return buffer.toString();
  }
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
