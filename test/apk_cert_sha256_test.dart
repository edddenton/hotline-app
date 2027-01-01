import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _expected =
    'b52c90a1d6fc8ae3f7b91230f680b2db3a86b6e619e49195cb40068bb04045a6';

void main() {
  test('parses the SHA-256 digest from sample apksigner output', () async {
    final samples = <String, String>{
      'legacy signer line': '''
Verifies
Verified using v2 scheme (APK Signature Scheme v2): true
Signer #1 certificate DN: CN=Hotline
Signer #1 certificate SHA-256 digest: $_expected
Signer #1 certificate SHA-1 digest: 0000000000000000000000000000000000000000
''',
      'colon-separated digest': '''
Signer #1 certificate SHA-256 digest: B5:2C:90:A1:D6:FC:8A:E3:F7:B9:12:30:F6:80:B2:DB:3A:86:B6:E6:19:E4:91:95:CB:40:06:8B:B0:40:45:A6
''',
      'v3 signer label': '''
Number of signers: 1
V3.0 Signer: certificate SHA-256 digest: $_expected
V3.0 Signer: certificate SHA-1 digest: 0000000000000000000000000000000000000000
''',
      'digest on the next line': '''
Signer #1 certificate SHA-256 digest:
B5 2C 90 A1 D6 FC 8A E3 F7 B9 12 30 F6 80 B2 DB 3A 86 B6 E6 19 E4 91 95 CB 40 06 8B B0 40 45 A6
''',
    };

    for (final entry in samples.entries) {
      expect(await _parse(entry.value), _expected, reason: entry.key);
    }
  });

  test('rejects apksigner output with no SHA-256 digest', () async {
    final result = await _run('Signer #1 certificate SHA-1 digest: abcd\n');
    expect(result.exitCode, isNot(0));
  });
}

Future<String> _parse(String sample) async {
  final result = await _run(sample);
  expect(result.exitCode, 0, reason: result.stderr.toString());
  return result.stdout.toString().trim();
}

Future<ProcessResult> _run(String sample) async {
  final process = await Process.start('bash', ['tool/apk_cert_sha256.sh']);
  process.stdin.write(sample);
  await process.stdin.close();
  final stdout = await process.stdout.transform(const SystemEncoding().decoder).join();
  final stderr = await process.stderr.transform(const SystemEncoding().decoder).join();
  final code = await process.exitCode;
  return ProcessResult(process.pid, code, stdout, stderr);
}
