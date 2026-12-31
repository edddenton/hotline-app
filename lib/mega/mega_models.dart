class MegaException implements Exception {
  MegaException(this.message, {this.code, this.step, this.retryable = false});

  final String message;
  final int? code;
  final String? step;
  final bool retryable;

  @override
  String toString() => message;
}

class MegaTwoFactorRequired extends MegaException {
  MegaTwoFactorRequired()
      : super('Two-factor authentication is required.', code: -26);
}

class MegaSession {
  MegaSession({required this.sid, required this.masterKey});

  final String sid;
  final String masterKey;

  Map<String, String> toJson() => {'sid': sid, 'masterKey': masterKey};

  factory MegaSession.fromJson(Map<String, dynamic> json) {
    return MegaSession(
      sid: json['sid'] as String,
      masterKey: json['masterKey'] as String,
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
  bool get isFolder =>
      kind == MegaNodeKind.folder || kind == MegaNodeKind.root;
}

class MegaDownloadProgress {
  MegaDownloadProgress(this.received, this.total);

  final int received;
  final int total;

  double get fraction => total <= 0 ? 0 : received / total;
}
