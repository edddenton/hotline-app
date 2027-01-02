import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../mega/mega_client.dart';
import '../mega/mega_models.dart';
import '../settings/app_settings.dart';
import 'issue_cache.dart';
import 'issue_matcher.dart';
import 'issue_sort.dart';
import 'library_catalog.dart';

class LibrarySnapshot {
  LibrarySnapshot({
    required this.issues,
    required this.covers,
    required this.cachedHandles,
    this.offline = false,
  });

  final List<MagazineIssue> issues;
  final Map<String, File> covers;
  final Set<String> cachedHandles;
  final bool offline;

  List<String> get years {
    final seen = <String>{};
    final years = <String>[];
    for (final issue in issues) {
      if (seen.add(issue.year)) {
        years.add(issue.year);
      }
    }
    return years;
  }
}

class LibraryService {
  LibraryService({
    required this.client,
    required this.settingsStore,
    this._cache,
  });

  final MegaClient client;
  final SettingsStore settingsStore;
  IssueCache? _cache;
  LibraryCatalog? _catalog;

  Future<IssueCache> cacheStore() async {
    if (_cache != null) {
      return _cache!;
    }
    final support = await getApplicationSupportDirectory();
    final store = IssueCache(Directory('${support.path}/hotline-cache'));
    await store.ensureReady();
    _cache = store;
    _catalog = LibraryCatalog(File('${support.path}/hotline-cache/library.json'));
    return store;
  }

  Future<LibraryCatalog> catalog() async {
    await cacheStore();
    return _catalog!;
  }

  Future<AppSettings> settings() => settingsStore.load();

  Future<void> enforceCachePolicy({String? keepHandle}) async {
    final store = await cacheStore();
    final settings = await settingsStore.load();
    await store.enforcePolicy(
      maxBytes: settings.cacheCapBytes,
      keepHandle: keepHandle,
    );
  }

  /// Local catalog and cached covers only. Does not contact MEGA.
  Future<LibrarySnapshot?> loadCached() => _loadOffline();

  Future<LibrarySnapshot> load({bool refresh = false}) async {
    try {
      if (refresh || !client.isLoggedIn) {
        await client.refreshNodes();
      }
      final snapshot = await _loadRemote();
      await (await catalog()).save(snapshot.issues);
      await enforceCachePolicy();
      return snapshot;
    } catch (error) {
      if (isDefinitiveAuthRejection(error)) {
        rethrow;
      }
      final offline = await _loadOffline();
      if (offline != null) {
        return offline;
      }
      rethrow;
    }
  }

  Future<LibrarySnapshot> _loadRemote() async {
    final yearNodes = await client.listFolder(MegaClient.issuesRoot);
    final years = sortedYearNames(
      yearNodes.where((node) => node.isFolder && node.name.isNotEmpty).map((node) => node.name),
    );
    final issues = <MagazineIssue>[];
    for (final year in years) {
      final nodes = await client.listFolder('${MegaClient.issuesRoot}/$year');
      final files = nodes
          .where((node) => node.isFile && node.name.isNotEmpty)
          .map(
            (node) => RemoteFile(
              handle: node.handle,
              name: node.name,
              size: node.size,
              createdAt: node.createdAt,
            ),
          );
      issues.addAll(await _applyMeta(matchIssues(files, year: year)));
    }
    issues.sort(compareIssues);
    return _snapshotFor(issues, offline: false);
  }

  Future<LibrarySnapshot?> _loadOffline() async {
    final issues = await (await catalog()).load();
    if (issues.isEmpty) {
      return null;
    }
    return _snapshotFor(issues, offline: true, downloadMissingCovers: false);
  }

  Future<LibrarySnapshot> _snapshotFor(
    List<MagazineIssue> issues, {
    required bool offline,
    bool downloadMissingCovers = true,
  }) async {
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
      if (local == null && downloadMissingCovers) {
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
        covers[_coverKey(issue)] = local;
      }
    }

    return LibrarySnapshot(
      issues: issues,
      covers: covers,
      cachedHandles: cached,
      offline: offline,
    );
  }

  Future<List<MagazineIssue>> _applyMeta(List<MagazineIssue> issues) async {
    final updated = <MagazineIssue>[];
    for (final issue in issues) {
      final metaFile = issue.meta;
      if (metaFile == null) {
        updated.add(issue);
        continue;
      }
      try {
        final node = client.nodeByHandle(metaFile.handle);
        if (node == null) {
          updated.add(issue);
          continue;
        }
        final decoded = jsonDecode(await client.downloadTextFile(node));
        if (decoded is! Map) {
          updated.add(issue);
          continue;
        }
        final meta = decoded.map((key, value) => MapEntry(key.toString(), value));
        final fileDate =
            issue.issue.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        updated.add(
          issue.copyWith(
            title: titleFromIssueMeta(meta),
            sortDate: issueSortDate(
              name: issue.baseName,
              fileDate: fileDate,
              metaDate: dateFromIssueMeta(meta),
            ),
            lastCall: meta['lastCall'] == true,
            blindPick: meta['blindPick']?.toString() ?? '',
          ),
        );
      } catch (_) {
        updated.add(issue);
      }
    }
    return updated;
  }

  String coverKey(MagazineIssue issue) => _coverKey(issue);

  String _coverKey(MagazineIssue issue) => '${issue.year}/${issue.baseName}';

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
      await store.markIssueOpened(issue.issue.handle);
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
      await enforceCachePolicy(keepHandle: issue.issue.handle);
      if (!await committed.exists()) {
        throw MegaException('The downloaded issue could not be kept in the cache.');
      }
      return committed;
    } catch (error) {
      if (await temp.exists()) {
        await temp.delete();
      }
      rethrow;
    }
  }

  Future<void> clearCache() async {
    final store = await cacheStore();
    await store.clear();
  }

  Future<void> clearLocalData() async {
    await clearCache();
    final catalogFile = (await catalog()).file;
    if (await catalogFile.exists()) {
      await catalogFile.delete();
    }
  }
}
