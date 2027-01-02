import 'dart:convert';

import 'likes_file.dart';

/// JavaScript that paints saved likes onto an issue that has already loaded.
String likesApplyScript(LikesFile likes) {
  final payload = jsonEncode(
    likes.likes.map((key, value) => MapEntry(key, value.toJson())),
  );
  return '''
(function () {
  var likes = $payload;
  window.__hotlineLikes = likes;
  var tries = 0;
  function apply() {
    if (window.hotlineApplyLikes) {
      window.hotlineApplyLikes(likes);
      if (window.hotlineRefreshTagTray) window.hotlineRefreshTagTray();
      if (window.hotlineApplyBlindPick) window.hotlineApplyBlindPick(${likes.blindPick?.rating ?? 0});
      return true;
    }
    tries += 1;
    if (tries < 40) setTimeout(apply, 50);
    return false;
  }
  apply();
})()
''';
}
