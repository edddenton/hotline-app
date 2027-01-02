import 'likes_file.dart';

/// True when a Callback issue already has [cap] likes and this photo is not one of them.
bool callbackCapBlocks({
  required LikesFile file,
  required String photoId,
  required int cap,
  required bool wouldLike,
}) {
  if (!file.callback || !wouldLike) {
    return false;
  }
  if (file.likes[photoId]?.liked == true) {
    return false;
  }
  return file.likedCount >= cap;
}
