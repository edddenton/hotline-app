import 'dart:typed_data';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/mega/mega_client.dart';
import 'package:hotline/mega/mega_crypto.dart';
import 'package:hotline/mega/session_store.dart';
import 'package:pointycastle/export.dart';

Uint8List _mpi(BigInt value) {
  final bitLength = value.bitLength;
  final byteLength = (bitLength + 7) >> 3;
  final body = _fixedBytes(value, byteLength);
  return Uint8List.fromList([
    (bitLength >> 8) & 0xff,
    bitLength & 0xff,
    ...body,
  ]);
}

Uint8List _fixedBytes(BigInt value, int length) {
  var hex = value.toRadixString(16);
  if (hex.length.isOdd) {
    hex = '0$hex';
  }
  final raw = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < raw.length; i++) {
    raw[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  if (raw.length == length) {
    return raw;
  }
  final out = Uint8List(length);
  out.setRange(length - raw.length, length, raw);
  return out;
}

void main() {
  test('RSA session id keeps leading zero bytes that a raw integer drops', () {
    final p = (BigInt.one << 1023) | BigInt.one;
    final q = (BigInt.one << 1023) | BigInt.from(3);
    final sid = Uint8List.fromList([
      0,
      ...List<int>.generate(42, (index) => index + 1),
    ]);
    final plainBytes = Uint8List(254);
    plainBytes.setRange(0, 43, sid);
    for (var i = 43; i < plainBytes.length; i++) {
      plainBytes[i] = 0x5a;
    }
    var plain = BigInt.zero;
    for (final byte in plainBytes) {
      plain = (plain << 8) | BigInt.from(byte);
    }

    final extracted = megaSessionIdFromPlaintext(plain, p, q);
    expect(extracted, sid);
    expect(extracted.first, 0);
  });

  test('RSA decrypt recovers a MEGA session id from csid', () {
    final random = FortunaRandom()
      ..seed(
        KeyParameter(
          Uint8List.fromList(List<int>.generate(32, (index) => index + 3)),
        ),
      );
    final generator = RSAKeyGenerator()
      ..init(
        ParametersWithRandom(
          RSAKeyGeneratorParameters(BigInt.from(3), 2048, 64),
          random,
        ),
      );
    final pair = generator.generateKeyPair();
    final publicKey = pair.publicKey as RSAPublicKey;
    final privateKey = pair.privateKey as RSAPrivateKey;

    final sid = Uint8List.fromList([
      0,
      ...List<int>.generate(42, (index) => 40 + index),
    ]);
    final plainBytes = Uint8List(256);
    plainBytes.setRange(2, 45, sid);
    for (var i = 45; i < plainBytes.length; i++) {
      plainBytes[i] = 0xa5;
    }
    var plain = BigInt.zero;
    for (final byte in plainBytes) {
      plain = (plain << 8) | BigInt.from(byte);
    }
    final cipher = plain.modPow(publicKey.exponent!, publicKey.modulus!);
    final csid = _mpi(cipher);
    final key = MegaRsaPrivateKey(
      p: privateKey.p!,
      q: privateKey.q!,
      d: privateKey.privateExponent!,
      u: privateKey.q!.modInverse(privateKey.p!),
    );

    expect(rsaDecryptSession(csid, key), sid);
  });

  test(
    'confirmed-account login fetches nodes after rebuilding the session id',
    () async {
      final random = FortunaRandom()
        ..seed(
          KeyParameter(
            Uint8List.fromList(List<int>.generate(32, (index) => index + 9)),
          ),
        );
      final generator = RSAKeyGenerator()
        ..init(
          ParametersWithRandom(
            RSAKeyGeneratorParameters(BigInt.from(3), 2048, 64),
            random,
          ),
        );
      final pair = generator.generateKeyPair();
      final publicKey = pair.publicKey as RSAPublicKey;
      final privateKey = pair.privateKey as RSAPrivateKey;

      const email = 'nobody@example.com';
      const password = 'not-a-real-password';
      final salt = Uint8List.fromList(List<int>.filled(16, 4));
      final derived = prepareKeyV2(
        Uint8List.fromList(utf8.encode(password)),
        salt,
      );
      final passwordAes = Uint8List.fromList(derived.sublist(0, 16));
      final masterKey = Uint8List.fromList(
        List<int>.generate(16, (index) => 20 + index),
      );

      final userHandle = 'abcdefghijk';
      final sid = Uint8List(43);
      sid.setRange(0, 16, List<int>.generate(16, (index) => index + 1));
      sid.setRange(16, 27, utf8.encode(userHandle));
      sid.setRange(27, 43, List<int>.generate(16, (index) => 80 + index));

      final plainBytes = Uint8List(256);
      plainBytes.setRange(2, 45, sid);
      for (var i = 45; i < plainBytes.length; i++) {
        plainBytes[i] = 0x3c;
      }
      var plain = BigInt.zero;
      for (final byte in plainBytes) {
        plain = (plain << 8) | BigInt.from(byte);
      }
      final cipher = plain.modPow(publicKey.exponent!, publicKey.modulus!);

      final privk = Uint8List.fromList([
        ..._mpi(privateKey.p!),
        ..._mpi(privateKey.q!),
        ..._mpi(privateKey.privateExponent!),
        ..._mpi(privateKey.q!.modInverse(privateKey.p!)),
      ]);
      final paddedPrivk = Uint8List(((privk.length + 15) ~/ 16) * 16);
      paddedPrivk.setRange(0, privk.length, privk);

      final commands = <Map<String, dynamic>>[];
      final client = MegaClient(
        sessionStore: MemorySessionStore(),
        apiCall: (command) async {
          commands.add(Map<String, dynamic>.from(command));
          if (command['a'] == 'us0') {
            return {'v': 2, 's': megaBase64Encode(salt)};
          }
          if (command['a'] == 'us') {
            return {
              'k': megaBase64Encode(aesEcbEncrypt(passwordAes, masterKey)),
              'privk': megaBase64Encode(aesEcbEncrypt(masterKey, paddedPrivk)),
              'csid': megaBase64Encode(_mpi(cipher)),
              'u': userHandle,
            };
          }
          if (command['a'] == 'ug') {
            return {'u': userHandle};
          }
          if (command['a'] == 'f') {
            return {
              'f': [
                {'h': 'AAAAAAAA', 't': 2, 'p': ''},
              ],
            };
          }
          fail('unexpected command ${command['a']}');
        },
      );

      await client.login(email: email, password: password);

      expect(commands.map((command) => command['a']), [
        'us0',
        'us',
        'ug',
        'f',
      ]);
      expect(commands.last, buildFetchNodesRequest());
      expect(client.isLoggedIn, isTrue);
    },
  );
}
