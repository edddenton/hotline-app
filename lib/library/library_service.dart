import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../mega/mega_client.dart';
import '../mega/mega_models.dart';
import 'issue_cache.dart';
import 'issue_matcher.dart';

class LibrarySnapshot {
  LibrarySnapshot({
    required this.issues,
    required this.covers,
    required this.cachedHandles,
  });

  final List<MagazineIssue> issues;
  final Map<String, File> covers;
  final Set<String> cachedHandles;
}

class LibraryService {
  LibraryService({
    required this.client,
    this._cache,
  });

  final MegaClient client;
  IssueCache? _cache;

  Future<IssueCache> cacheStore() async {
    if (_cache != null) {
      return _cache!;
    }
    final support = await getApplicationSupportDirectory();
    final store = IssueCache(Directory('${support.path}/hotline-cache'));
    await store.ensureReady();
    _cache = store;
    return store;
  }

  Future<LibrarySnapshot> load({bool refresh = false}) async {
    if (refresh || !client.isLoggedIn) {
      await client.refreshNodes();
    }
    final nodes = await client.listFolder(MegaClient.issuesPath);
    final files = nodes
        .where((node) => node.isFile && node.name.isNotEmpty)
        .map(
          (node) => RemoteFile(
            handle: node.handle,
            name: node.name,
            size: node.size,
          ),
        )
        .toList();
    final issues = matchIssues(files);
    final store = await cacheStore();
    final covers = <String, File>{};
    final cached = <String>{};

    for (final issue in issues) {
      final cachedIssue = await store.lookupIssue(issue.issue.handle, issue.issue.size);
      if (cachedIssue != null) {
        cached.add(issue.issue.handle);
      }
      final cover = issue.cover;
      if (cover == null) {
        continue;
      }
      var local = await store.lookupCover(cover.handle, cover.size);
      if (local == null) {
        final node = client.nodeByHandle(cover.handle);
        if (node != null) {
          final temp = await store.createTempFile('cover');
          try {
            await client.downloadToFile(node: node, destination: temp);
            local = await store.commitCover(
              handle: cover.handle,
              fileName: cover.name,
              size: cover.size,
              tempFile: temp,
            );
          } catch (_) {
            if (await temp.exists()) {
              await temp.delete();
            }
          }
        }
      }
      if (local != null) {
        covers[issue.baseName] = local;
      }
    }

    return LibrarySnapshot(issues: issues, covers: covers, cachedHandles: cached);
  }

  Future<bool> isIssueCached(MagazineIssue issue) async {
    final store = await cacheStore();
    final existing = await store.lookupIssue(
      issue.issue.handle,
      issue.issue.size,
    );
    return existing != null;
  }

  Future<File> openIssue(
    MagazineIssue issue, {
    void Function(MegaDownloadProgress progress)? onProgress,
  }) async {
    final store = await cacheStore();
    final existing = await store.lookupIssue(issue.issue.handle, issue.issue.size);
    if (existing != null) {
      return existing;
    }
    final node = client.nodeByHandle(issue.issue.handle);
    if (node == null) {
      throw MegaException('This issue is no longer in the MEGA folder.');
    }
    final temp = await store.createTempFile('issue');
    try {
      await client.downloadToFile(
        node: node,
        destination: temp,
        onProgress: onProgress,
      );
      final committed = await store.commitIssue(
        handle: issue.issue.handle,
        fileName: issue.issue.name,
        size: issue.issue.size,
        tempFile: temp,
      );
      return committed;
    } catch (error) {
      if (await temp.exists()) {
        await temp.delete();
      }
      rethrow;
    }
  }

  Future<void> clearLocalData() async {
    final store = await cacheStore();
    await store.clear();
  }
}
