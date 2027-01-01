class MegaException implements Exception {
  MegaException(this.message, {this.code, this.step, this.retryable = false});

  final String message;
  final int? code;
  final String? step;
  final bool retryable;

  @override
  String toString() => message;
}

/// MEGA rejected the saved session itself. Network failures are not included.
bool isDefinitiveAuthRejection(Object error) {
  if (error is! MegaException) {
    return false;
  }
  const codes = {-8, -11, -15, -16};
  return codes.contains(error.code);
}

class MegaTwoFactorRequired extends MegaException {
  MegaTwoFactorRequired()
    : super('Two-factor authentication is required.', code: -26);
}

class MegaSession {
  MegaSession({
    required this.sid,
    required this.masterKey,
    this.version = currentVersion,
  });

  /// Bump this when the stored session layout or session-id derivation changes.
  static const currentVersion = 2;

  final String sid;
  final String masterKey;
  final int version;

  bool get isCurrent => version == currentVersion;

  Map<String, Object> toJson() => {
    'version': version,
    'sid': sid,
    'masterKey': masterKey,
  };

  factory MegaSession.fromJson(Map<String, dynamic> json) {
    final versionValue = json['version'];
    final version = versionValue is num
        ? versionValue.toInt()
        : int.tryParse('$versionValue') ?? 1;
    return MegaSession(
      sid: json['sid'] as String,
      masterKey: json['masterKey'] as String,
      version: version,
    );
  }
}

enum MegaNodeKind { file, folder, root, inbox, trash }

class MegaNode {
  MegaNode({
    required this.handle,
    required this.parentHandle,
    required this.kind,
    required this.name,
    required this.size,
    required this.createdAt,
    this.fileKey,
    this.folderKey,
  });

  final String handle;
  final String? parentHandle;
  final MegaNodeKind kind;
  final String name;
  final int size;
  final DateTime createdAt;
  final List<int>? fileKey;
  final List<int>? folderKey;

  bool get isFile => kind == MegaNodeKind.file;
  bool get isFolder => kind == MegaNodeKind.folder || kind == MegaNodeKind.root;
}

class MegaDownloadProgress {
  MegaDownloadProgress(this.received, this.total);

  final int received;
  final int total;

  double get fraction => total <= 0 ? 0 : received / total;
}
