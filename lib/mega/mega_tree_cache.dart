import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'mega_crypto.dart';
import 'mega_models.dart';

/// App-private cache of the parsed MEGA tree and its `sn` sequence number.
class MegaTreeCache {
  MegaTreeCache(this.directory);

  final Directory directory;

  File get _file => File('${directory.path}/mega-tree.json');

  Future<MegaTreeSnapshot?> load() async {
    if (!await _file.exists()) {
      return null;
    }
    try {
      final decoded = jsonDecode(await _file.readAsString());
      if (decoded is! Map || decoded['sn'] is! String || decoded['nodes'] is! List) {
        return null;
      }
      final nodes = <MegaNode>[];
      for (final raw in decoded['nodes'] as List) {
        if (raw is! Map) {
          continue;
        }
        final node = _nodeFromJson(raw.map((key, value) => MapEntry('$key', value)));
        if (node != null) {
          nodes.add(node);
        }
      }
      if (nodes.isEmpty) {
        return null;
      }
      return MegaTreeSnapshot(sn: decoded['sn'] as String, nodes: nodes);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(String sn, List<MegaNode> nodes) async {
    await directory.create(recursive: true);
    final payload = {
      'sn': sn,
      'nodes': [for (final node in nodes) _nodeToJson(node)],
    };
    final temp = File('${_file.path}.tmp');
    await temp.writeAsString(jsonEncode(payload), flush: true);
    await temp.rename(_file.path);
  }

  Future<void> clear() async {
    if (await _file.exists()) {
      await _file.delete();
    }
  }

  Map<String, Object?> _nodeToJson(MegaNode node) => {
    'h': node.handle,
    'p': node.parentHandle,
    't': node.kind.index,
    'n': node.name,
    's': node.size,
    'ts': node.createdAt.millisecondsSinceEpoch,
    if (node.fileKey != null) 'fk': megaBase64Encode(node.fileKey!),
    if (node.folderKey != null) 'dk': megaBase64Encode(node.folderKey!),
  };

  MegaNode? _nodeFromJson(Map<String, dynamic> raw) {
    final handle = raw['h'];
    final kindIndex = raw['t'];
    if (handle is! String || kindIndex is! num) {
      return null;
    }
    final index = kindIndex.toInt();
    if (index < 0 || index >= MegaNodeKind.values.length) {
      return null;
    }
    return MegaNode(
      handle: handle,
      parentHandle: raw['p'] as String?,
      kind: MegaNodeKind.values[index],
      name: raw['n'] as String? ?? '',
      size: (raw['s'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (raw['ts'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
      fileKey: _key(raw['fk']),
      folderKey: _key(raw['dk']),
    );
  }

  Uint8List? _key(Object? value) {
    if (value is! String || value.isEmpty) {
      return null;
    }
    try {
      return megaBase64Decode(value);
    } catch (_) {
      return null;
    }
  }
}

class MegaTreeSnapshot {
  const MegaTreeSnapshot({required this.sn, required this.nodes});

  final String sn;
  final List<MegaNode> nodes;
}

/// Applies MEGA `sc` action packets to a parsed node list.
List<MegaNode> applyMegaActionPackets(
  List<MegaNode> nodes,
  List<dynamic> packets,
  MegaNode? Function(Map<String, dynamic> raw) parseNode,
  MegaNode Function(MegaNode current, Map<dynamic, dynamic> packet) updateNode,
) {
  final byHandle = {for (final node in nodes) node.handle: node};
  for (final packet in packets) {
    if (packet is! Map) {
      continue;
    }
    final kind = packet['a'];
    if (kind == 't') {
      final tree = packet['t'];
      final added = tree is Map ? tree['f'] : null;
      if (added is! List) {
        continue;
      }
      for (final raw in added) {
        if (raw is! Map) {
          continue;
        }
        final node = parseNode(raw.map((key, value) => MapEntry('$key', value)));
        if (node != null) {
          byHandle[node.handle] = node;
        }
      }
    } else if (kind == 'u') {
      final handle = packet['n']?.toString();
      final current = handle == null ? null : byHandle[handle];
      if (current == null) {
        continue;
      }
      byHandle[handle!] = updateNode(current, packet);
    } else if (kind == 'd') {
      final handle = packet['n']?.toString();
      if (handle == null) {
        continue;
      }
      final moving = packet['m'] == 1;
      byHandle.remove(handle);
      if (!moving) {
        final doomed = <String>{handle};
        var grew = true;
        while (grew) {
          grew = false;
          for (final node in byHandle.values.toList()) {
            if (node.parentHandle != null && doomed.contains(node.parentHandle)) {
              doomed.add(node.handle);
              byHandle.remove(node.handle);
              grew = true;
            }
          }
        }
      }
    }
  }
  return byHandle.values.toList();
}

