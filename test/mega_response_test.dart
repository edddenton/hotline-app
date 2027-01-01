import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/mega/mega_client.dart';

void main() {
  test('the owner put reply is a seqtag plus an empty list', () {
    const raw = '[["!hD[9Z]",[]]]';
    final payload = unwrapMegaCsResponse(jsonDecode(raw));
    expect(payload, isEmpty);
    expect(putNodesSucceeded(payload), isTrue);
    expect(putNodesSucceeded(unwrapMegaCsResponse(jsonDecode('[["!hD[W1<",0]]'))), isTrue);
    expect(putNodesSucceeded(-9), isFalse);
    for (final raw in const [
      '[["!hD[W1<",[]]]',
      '[["!hD[c`;",[]]]',
      '[["!hD[rB<",[]]]',
      '[["!hD[}Nj",[]]]',
    ]) {
      expect(putNodesSucceeded(unwrapMegaCsResponse(jsonDecode(raw))), isTrue);
    }
  });

  test('a v3 put-nodes success is the 16-byte seqtag pair', () {
    const raw = '[["abcdefgh",0]]';
    expect(raw.length, 16);
    expect(unwrapMegaCsResponse(jsonDecode(raw)), 0);
  });

  test('a v3 put-nodes result object keeps the new node handle', () {
    final decoded = jsonDecode(
      '[["abcdefgh",{"f":[{"h":"node1234","t":0}]}]]',
    );
    final payload = unwrapMegaCsResponse(decoded);
    expect(payload, isA<Map>());
    expect((payload as Map)['f'], isA<List>());
  });

  test('a v3 error pair keeps the MEGA error code', () {
    expect(unwrapMegaCsResponse(jsonDecode('[["abcdefgh",-9]]')), -9);
  });

  test('a plain command array still unwraps to the command result', () {
    final payload = unwrapMegaCsResponse(
      jsonDecode('[{"f":[],"sn":"abc"}]'),
    );
    expect(payload, isA<Map>());
    expect((payload as Map)['sn'], 'abc');
    expect(unwrapMegaCsResponse(jsonDecode('[0]')), 0);
    expect(unwrapMegaCsResponse(-3), -3);
  });
}
