import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

/// MEGA URL-safe Base64 without padding.
String megaBase64Encode(List<int> data) {
  return base64Url.encode(data).replaceAll('=', '');
}

Uint8List megaBase64Decode(String input) {
  var normalized = input
      .replaceAll('-', '+')
      .replaceAll('_', '/')
      .replaceAll(',', '');
  final pad = (4 - normalized.length % 4) % 4;
  normalized = normalized.padRight(normalized.length + pad, '=');
  return Uint8List.fromList(base64.decode(normalized));
}

Uint8List aesEcbEncrypt(Uint8List key, Uint8List data) {
  return _aesEcb(true, key, data);
}

Uint8List aesEcbDecrypt(Uint8List key, Uint8List data) {
  return _aesEcb(false, key, data);
}

Uint8List _aesEcb(bool encrypt, Uint8List key, Uint8List data) {
  if (data.length % 16 != 0) {
    throw ArgumentError('AES-ECB input must be a multiple of 16 bytes');
  }
  final cipher = ECBBlockCipher(AESEngine())..init(encrypt, KeyParameter(key));
  final out = Uint8List(data.length);
  for (var offset = 0; offset < data.length; offset += 16) {
    cipher.processBlock(data, offset, out, offset);
  }
  return out;
}

Uint8List aesCbcEncrypt(Uint8List key, Uint8List data, {Uint8List? iv}) {
  return _aesCbc(true, key, data, iv ?? Uint8List(16));
}

Uint8List aesCbcDecrypt(Uint8List key, Uint8List data, {Uint8List? iv}) {
  return _aesCbc(false, key, data, iv ?? Uint8List(16));
}

Uint8List _aesCbc(bool encrypt, Uint8List key, Uint8List data, Uint8List iv) {
  if (data.length % 16 != 0) {
    throw ArgumentError('AES-CBC input must be a multiple of 16 bytes');
  }
  final cipher = CBCBlockCipher(AESEngine())
    ..init(encrypt, ParametersWithIV(KeyParameter(key), iv));
  final out = Uint8List(data.length);
  for (var offset = 0; offset < data.length; offset += 16) {
    cipher.processBlock(data, offset, out, offset);
  }
  return out;
}

/// Legacy MEGA password key derivation for account version 1.
Uint8List prepareKeyV1(Uint8List password) {
  var pkey = Uint8List.fromList(const [
    0x93,
    0xC4,
    0x67,
    0xE3,
    0x7D,
    0xB0,
    0xC7,
    0xA4,
    0xD1,
    0xBE,
    0x3F,
    0x81,
    0x01,
    0x52,
    0xCB,
    0x56,
  ]);
  for (var round = 0; round < 65536; round++) {
    for (var j = 0; j < password.length; j += 16) {
      final key = Uint8List(16);
      for (var i = 0; i < 16; i++) {
        final index = j + i;
        if (index < password.length) {
          key[i] = password[index];
        }
      }
      pkey = aesEcbEncrypt(key, pkey);
    }
  }
  return pkey;
}

/// MEGA account version 2 password derivation: PBKDF2-HMAC-SHA512, 100000 rounds.
Uint8List prepareKeyV2(Uint8List password, Uint8List salt) {
  final derivator = PBKDF2KeyDerivator(HMac(SHA512Digest(), 128))
    ..init(Pbkdf2Parameters(salt, 100000, 32));
  return derivator.process(password);
}

/// MEGA username hash used by version 1 login.
Uint8List stringHash(Uint8List data, Uint8List aesKey) {
  final h32 = Uint32List(4);
  for (var i = 0; i < data.length; i += 4) {
    var value = 0;
    final remaining = data.length - i;
    final take = remaining < 4 ? remaining : 4;
    for (var b = 0; b < take; b++) {
      value = (value << 8) | data[i + b];
    }
    if (take < 4) {
      value <<= (4 - take) * 8;
    }
    h32[(i ~/ 4) & 3] ^= value;
  }

  var hash = Uint8List(16);
  final bd = ByteData.sublistView(hash);
  for (var i = 0; i < 4; i++) {
    bd.setUint32(i * 4, h32[i], Endian.big);
  }
  for (var i = 0; i < 16384; i++) {
    hash = aesEcbEncrypt(aesKey, hash);
  }
  final result = Uint8List(8);
  result.setRange(0, 4, hash, 0);
  result.setRange(4, 8, hash, 8);
  return result;
}

class MegaFileKey {
  MegaFileKey({
    required this.aesKey,
    required this.nonce,
    required this.metaMac,
    required this.raw,
  });

  final Uint8List aesKey;
  final Uint8List nonce;
  final Uint8List metaMac;
  final Uint8List raw;
}

/// Split a 32-byte MEGA file key into AES key, CTR nonce and meta MAC.
MegaFileKey unpackFileKey(Uint8List fileKey) {
  if (fileKey.length != 32) {
    throw ArgumentError('MEGA file keys are 32 bytes');
  }
  final aesKey = Uint8List(16);
  for (var i = 0; i < 16; i++) {
    aesKey[i] = fileKey[i] ^ fileKey[i + 16];
  }
  return MegaFileKey(
    aesKey: aesKey,
    nonce: Uint8List.fromList(fileKey.sublist(16, 24)),
    metaMac: Uint8List.fromList(fileKey.sublist(24, 32)),
    raw: Uint8List.fromList(fileKey),
  );
}

Uint8List ctrCrypt(
  Uint8List aesKey,
  Uint8List nonce,
  Uint8List data, {
  int start = 0,
}) {
  if (start % 16 != 0) {
    throw ArgumentError('CTR start offset must be a multiple of 16');
  }
  final iv = Uint8List(16);
  iv.setRange(0, 8, nonce);
  _incrementCounter(iv, start ~/ 16);

  final cipher = CTRStreamCipher(AESEngine())
    ..init(false, ParametersWithIV(KeyParameter(aesKey), iv));
  final out = Uint8List(data.length);
  cipher.processBytes(data, 0, data.length, out, 0);
  return out;
}

void _incrementCounter(Uint8List iv, int blocks) {
  var remaining = blocks;
  var i = iv.length - 1;
  while (remaining > 0 && i >= 0) {
    final sum = iv[i] + (remaining & 0xff);
    iv[i] = sum & 0xff;
    remaining = (remaining >> 8) + (sum >> 8);
    i--;
  }
}

/// MEGA chunked CBC-MAC, condensed to 8 bytes.
class MegaMac {
  MegaMac(this.aesKey, Uint8List nonce)
    : _nonce = Uint8List.fromList(nonce.sublist(0, 8)) {
    _mac = Uint8List(16);
    _mac.setRange(0, 8, _nonce);
    _mac.setRange(8, 16, _nonce);
  }

  final Uint8List aesKey;
  final Uint8List _nonce;
  late Uint8List _mac;
  final List<Uint8List> _macs = [];
  int _pos = 0;
  int _increment = 131072;
  int _posNext = 131072;
  final BytesBuilder _pending = BytesBuilder(copy: false);

  void update(List<int> data) {
    _pending.add(data);
    final buffered = _pending.takeBytes();
    final complete = buffered.length - (buffered.length % 16);
    if (complete > 0) {
      _updateBlocks(Uint8List.fromList(buffered.sublist(0, complete)));
    }
    if (complete < buffered.length) {
      _pending.add(buffered.sublist(complete));
    }
  }

  Uint8List finish() {
    final tail = _pending.takeBytes();
    if (tail.isNotEmpty) {
      final padded = Uint8List(16);
      padded.setRange(0, tail.length, tail);
      _updateBlocks(padded);
    }
    _macs.add(Uint8List.fromList(_mac));
    var condensed = Uint8List(16);
    for (final item in _macs) {
      for (var j = 0; j < 16; j++) {
        condensed[j] ^= item[j];
      }
      condensed = aesEcbEncrypt(aesKey, condensed);
    }
    final out = Uint8List(8);
    final bd = ByteData.sublistView(condensed);
    final outBd = ByteData.sublistView(out);
    outBd.setUint32(0, bd.getUint32(0) ^ bd.getUint32(4));
    outBd.setUint32(4, bd.getUint32(8) ^ bd.getUint32(12));
    return out;
  }

  void _updateBlocks(Uint8List buffer) {
    for (var i = 0; i < buffer.length; i += 16) {
      for (var j = 0; j < 16; j++) {
        _mac[j] ^= buffer[i + j];
      }
      _mac = aesEcbEncrypt(aesKey, _mac);
      _pos += 16;
      if (_pos >= _posNext) {
        _macs.add(Uint8List.fromList(_mac));
        _mac = Uint8List(16);
        _mac.setRange(0, 8, _nonce);
        _mac.setRange(8, 16, _nonce);
        if (_increment < 1048576) {
          _increment += 131072;
        }
        _posNext += _increment;
      }
    }
  }
}

Map<String, dynamic>? unpackAttributes(Uint8List decrypted) {
  var end = 0;
  while (end < decrypted.length && decrypted[end] != 0) {
    end++;
  }
  final text = utf8.decode(decrypted.sublist(0, end), allowMalformed: true);
  if (!text.startsWith('MEGA{"')) {
    return null;
  }
  try {
    final decoded = jsonDecode(text.substring(4));
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    if (decoded is Map) {
      return decoded.map((key, value) => MapEntry(key.toString(), value));
    }
  } catch (_) {}
  return null;
}

/// Pack an AES key, CTR nonce and meta MAC back into a 32-byte MEGA file key.
Uint8List packFileKey(Uint8List aesKey, Uint8List nonce, Uint8List metaMac) {
  if (aesKey.length != 16 || nonce.length != 8 || metaMac.length != 8) {
    throw ArgumentError('MEGA file key parts have the wrong length');
  }
  final raw = Uint8List(32);
  raw.setRange(16, 24, nonce);
  raw.setRange(24, 32, metaMac);
  for (var i = 0; i < 16; i++) {
    raw[i] = aesKey[i] ^ raw[i + 16];
  }
  return raw;
}

Uint8List encryptAttributes(Map<String, Object?> attributes, Uint8List nodeAesKey) {
  final payload = utf8.encode('MEGA${jsonEncode(attributes)}');
  final paddedLength = payload.length + ((16 - payload.length % 16) % 16);
  final padded = Uint8List(paddedLength);
  padded.setRange(0, payload.length, payload);
  return aesCbcEncrypt(nodeAesKey, padded);
}

Uint8List decryptAttributes(Uint8List encrypted, Uint8List nodeAesKey) {
  final paddedLength = encrypted.length + ((16 - encrypted.length % 16) % 16);
  final padded = Uint8List(paddedLength);
  padded.setRange(0, encrypted.length, encrypted);
  return aesCbcDecrypt(nodeAesKey, padded);
}

class MegaRsaPrivateKey {
  MegaRsaPrivateKey({
    required this.p,
    required this.q,
    required this.d,
    required this.u,
  });

  final BigInt p;
  final BigInt q;
  final BigInt d;
  final BigInt u;
}

MegaRsaPrivateKey? decodePrivateKey(Uint8List privk) {
  var offset = 0;
  final parts = <BigInt>[];
  for (var i = 0; i < 4; i++) {
    if (offset + 2 > privk.length) {
      return null;
    }
    final bitLength = (privk[offset] << 8) | privk[offset + 1];
    final byteLength = (bitLength + 7) >> 3;
    final mpiLength = byteLength + 2;
    if (offset + mpiLength > privk.length) {
      return null;
    }
    parts.add(_mpiToBigInt(privk.sublist(offset, offset + mpiLength)));
    offset += mpiLength;
  }
  return MegaRsaPrivateKey(p: parts[0], q: parts[1], d: parts[2], u: parts[3]);
}

/// MEGA session id length in bytes. The API `sid` is this value, base64url-encoded.
const megaSessionIdLength = 43;

Uint8List rsaDecryptSession(Uint8List csid, MegaRsaPrivateKey key) {
  final cipher = _mpiToBigInt(csid);
  final modulus = key.p * key.q;
  final plain = cipher.modPow(key.d, modulus);
  return megaSessionIdFromPlaintext(plain, key.p, key.q);
}

/// Rebuilds the 43-byte MEGA session id from an RSA plaintext.
///
/// The official SDK keeps the leading zero bytes that a raw integer encoding
/// drops. The encoded length is `max(byteLength(p) + byteLength(q) - 2,
/// byteLength(plaintext))`, and the session id is the first 43 bytes of that
/// big-endian value.
Uint8List megaSessionIdFromPlaintext(BigInt plain, BigInt p, BigInt q) {
  final factorBytes = _byteLength(p) + _byteLength(q);
  final plainBytes = _byteLength(plain);
  final encodedLength = plainBytes > factorBytes - 2
      ? plainBytes
      : factorBytes - 2;
  final encoded = _bigIntToFixedBytes(plain, encodedLength);
  if (encoded.length < megaSessionIdLength) {
    throw ArgumentError('MEGA RSA session plaintext is too short');
  }
  return Uint8List.fromList(encoded.sublist(0, megaSessionIdLength));
}

int _byteLength(BigInt value) {
  if (value == BigInt.zero) {
    return 1;
  }
  return (value.bitLength + 7) >> 3;
}

Uint8List _bigIntToFixedBytes(BigInt value, int length) {
  final raw = _bigIntToBytes(value);
  if (raw.length == length) {
    return raw;
  }
  if (raw.length > length) {
    return Uint8List.fromList(raw.sublist(raw.length - length));
  }
  final out = Uint8List(length);
  out.setRange(length - raw.length, length, raw);
  return out;
}

BigInt _mpiToBigInt(List<int> mpi) {
  if (mpi.length < 2) {
    return BigInt.zero;
  }
  var value = BigInt.zero;
  for (var i = 2; i < mpi.length; i++) {
    value = (value << 8) | BigInt.from(mpi[i]);
  }
  return value;
}

Uint8List _bigIntToBytes(BigInt value) {
  if (value == BigInt.zero) {
    return Uint8List.fromList([0]);
  }
  var hex = value.toRadixString(16);
  if (hex.length.isOdd) {
    hex = '0$hex';
  }
  final out = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

/// Solve a MEGA hashcash challenge of the form `1:easiness:ignored:token`.
Future<String> solveHashcash(String challenge) async {
  final parts = challenge.split(':');
  if (parts.length < 4 || parts[0] != '1') {
    throw ArgumentError('Unsupported hashcash challenge');
  }
  final easiness = int.parse(parts[1]);
  final token = megaBase64Decode(parts[3]);
  final base = ((easiness & 63) << 1) + 1;
  final shifts = ((easiness >> 6) * 7) + 3;
  final threshold = base << shifts;

  final body = Uint8List(4 + 262144 * 48);
  for (var i = 0; i < 262144; i++) {
    body.setRange(4 + i * 48, 4 + (i + 1) * 48, token);
  }

  final prefix = Uint8List(4);
  final view = ByteData.sublistView(prefix);
  var nonce = 0;
  while (true) {
    view.setUint32(0, nonce, Endian.big);
    body.setRange(0, 4, prefix);
    final digest = sha256.convert(body).bytes;
    final head =
        (digest[0] << 24) | (digest[1] << 16) | (digest[2] << 8) | digest[3];
    if (head <= threshold) {
      return '1:${parts[3]}:${megaBase64Encode(prefix)}';
    }
    nonce = (nonce + 1) & 0xffffffff;
    if (nonce == 0) {
      throw StateError('Hashcash search exhausted');
    }
  }
}

Uint8List randomBytes(int length) {
  final random = Random.secure();
  return Uint8List.fromList(
    List<int>.generate(length, (_) => random.nextInt(256)),
  );
}

bool constantTimeEquals(List<int> a, List<int> b) {
  if (a.length != b.length) {
    return false;
  }
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}
