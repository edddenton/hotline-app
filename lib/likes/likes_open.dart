import 'likes_file.dart';

/// Paints saved likes immediately, then paints again after MEGA sync.
///
/// Waiting for the MEGA load before the first paint leaves every heart empty
/// for as long as that load, or the launch cleanup in front of it, is running.
Future<LikesFile> openIssueLikes({
  required Future<LikesFile?> Function() readLocal,
  required Future<LikesFile> Function() loadRemote,
  required void Function(LikesFile likes) apply,
  required LikesFile empty,
}) async {
  final local = await readLocal() ?? empty;
  apply(local);
  final likes = await loadRemote();
  apply(likes);
  return likes;
}
