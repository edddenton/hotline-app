import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/mega/mega_crypto.dart';

Uint8List hex(String value) {
  final out = Uint8List(value.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(value.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

String toHex(List<int> bytes) {
  return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

Uint8List testBuffer(int size, {int start = 0, int step = 1}) {
  final buffer = Uint8List(size);
  for (var i = 0; i < size; i++) {
    buffer[i] = (start + i * step) % 255;
  }
  return buffer;
}

void main() {
  test('MEGA base64 is URL-safe and unpadded', () {
    expect(megaBase64Encode(const [0, 1, 2, 250, 251, 252, 253]), 'AAEC-vv8_Q');
    expect(megaBase64Decode('AAEC-vv8_Q'), [0, 1, 2, 250, 251, 252, 253]);
  });

  test('prepareKey v1 matches known MEGA vectors', () {
    expect(toHex(prepareKeyV1(testBuffer(8))), 'c4589a459956887caf0b408635c3c03b');
    expect(toHex(prepareKeyV1(testBuffer(10))), '59930b1c55d783ac77df4c4ff261b0f1');
  });

  test('string hash matches known MEGA vectors', () {
    final key = prepareKeyV1(testBuffer(8));
    expect(toHex(stringHash(testBuffer(10), key)), '9e791646c66840b5');
    expect(toHex(stringHash(testBuffer(16), key)), '6ba07aca224e84a4');
  });

  test('prepareKey v2 uses PBKDF2-HMAC-SHA512', () {
    final derived = prepareKeyV2(
      Uint8List.fromList(utf8.encode('correct horse battery staple')),
      Uint8List.fromList(utf8.encode('0123456789abcdef0123456789abcdef')),
    );
    expect(toHex(derived), '7b01a6f3b5e4fb2b0399451b78922e0fedb007944947c50b2100f2aa2a649a92');
  });

  test('AES-ECB and AES-CBC round-trip MEGA blocks', () {
    final key = testBuffer(16);
    final plain = testBuffer(16, start: 3);
    expect(toHex(aesEcbEncrypt(key, plain)), '584cec831b8dd91dbdf3f30c99144328');
    expect(aesEcbDecrypt(key, aesEcbEncrypt(key, plain)), plain);

    final attrPlain = Uint8List(32);
    attrPlain.setRange(0, 22, utf8.encode('MEGA{"n":"Issue.html"}'));
    expect(
      toHex(aesCbcEncrypt(key, attrPlain)),
      'f376264fda4b4a8612e3ba1d87eadede0fa46a6fd6803735203f1e2163e0f916',
    );
    expect(unpackAttributes(aesCbcDecrypt(key, aesCbcEncrypt(key, attrPlain)))?['n'], 'Issue.html');
  });

  test('file key unpack, CTR decrypt and MAC match MEGA layout', () {
    final fileKey = testBuffer(32, start: 7);
    final unpacked = unpackFileKey(fileKey);
    expect(toHex(unpacked.aesKey), '10101010101010101030303030303030');
    expect(toHex(unpacked.nonce), '1718191a1b1c1d1e');

    final plain = Uint8List.fromList(
      utf8.encode('Hotline magazine issue payload for crypto tests. 0123456789'),
    );
    final cipher = hex(
      '1a52e03c8ea52c612918a50feafb89c46d496c575a65185fef7e431ffd28e2eb179d99788bb6a8513a24cecc59f9ee10fd6dcd5f07eeaf7feb848c',
    );
    expect(ctrCrypt(unpacked.aesKey, unpacked.nonce, cipher), plain);

    final mac = MegaMac(unpacked.aesKey, unpacked.nonce)..update(plain);
    expect(toHex(mac.finish()), '82ce34227719dec5');

    final big = Uint8List(131104)..fillRange(0, 131104, 0x5a);
    final macBig = MegaMac(unpacked.aesKey, unpacked.nonce)..update(big);
    expect(toHex(macBig.finish()), '36aadbab6d5a319a');
  });
}
