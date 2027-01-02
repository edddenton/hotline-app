/// Tag tray injected into every issue, including issues built before 1.1.
const hotlineTagTrayScript = r'''

(function () {
  if (window.__hotlineTagTrayVersion === 5) return;
  window.__hotlineTagTrayVersion = 5;
  window.__hotlineTagTray = 4;

  var tray = null;
  var mode = "positive";
  var expanded = null;
  var open = false;
  var defaults = {"callbackMultiplier":2,"tags":[{"id":"pose","label":"Pose","polarity":"positive","kind":"taste","explainer":"The body position itself works: sitting, lying, kneeling, arched, stretched. Not the camera angle or the expression."},{"id":"face","label":"Face","polarity":"positive","kind":"taste","explainer":"Her face is attractive in this shot: features and visibility. Not the expression."},{"id":"expression","label":"Expression","polarity":"positive","kind":"taste","explainer":"The look on her face or the mood: smile, eye contact, playful, calm."},{"id":"body","label":"Body","polarity":"positive","kind":"taste","explainer":"Her body or build is attractive. Not how the shot shows it; that is Pose or Angle.","details":[{"id":"chest","label":"Chest","explainer":"Chest is part of the appeal."},{"id":"butt","label":"Butt","explainer":"Butt is part of the appeal."},{"id":"stomach","label":"Stomach/abs","explainer":"Stomach or abs are part of the appeal."},{"id":"legs","label":"Legs","explainer":"Legs are part of the appeal."}]},{"id":"feet","label":"Feet","polarity":"positive","kind":"taste","explainer":"Her feet are especially attractive. Details say which parts are visible and appealing.","details":[{"id":"soles","label":"Soles","explainer":"Soles are visible and appealing."},{"id":"toes","label":"Toes","explainer":"Toes are visible and appealing."},{"id":"arches","label":"Arches","explainer":"Arches are visible and appealing."}]},{"id":"angle","label":"Angle","polarity":"positive","kind":"taste","explainer":"The camera position or framing makes the shot: low angle, overhead, close crop."},{"id":"setting","label":"Setting","polarity":"positive","kind":"taste","explainer":"The location or props add to the photo."},{"id":"outfit","label":"Outfit","polarity":"positive","kind":"taste","explainer":"What she is wearing, or partly wearing, is part of the appeal."},{"id":"neg-face","label":"Face","polarity":"negative","kind":"taste","explainer":"Her face is not attractive to Ed in this shot."},{"id":"neg-body","label":"Body","polarity":"negative","kind":"taste","explainer":"Her body or build is not attractive to Ed.","details":[{"id":"chest","label":"Chest","explainer":"Chest is the part that does not work."},{"id":"butt","label":"Butt","explainer":"Butt is the part that does not work."},{"id":"stomach","label":"Stomach/abs","explainer":"Stomach or abs are the part that does not work."},{"id":"legs","label":"Legs","explainer":"Legs are the part that does not work."}]},{"id":"neg-feet","label":"Feet","polarity":"negative","kind":"taste","explainer":"Her feet are not attractive to Ed.","details":[{"id":"out-of-focus","label":"Out of focus","explainer":"Feet are present but soft or blurry."},{"id":"cropped","label":"Cropped or hidden","explainer":"Feet are cut off by the frame or blocked."},{"id":"nail-color","label":"Nail color","explainer":"Nail color is unattractive."}]},{"id":"expression-off","label":"Expression off","polarity":"negative","kind":"taste","explainer":"A blank, forced, or odd face spoils an otherwise good shot."},{"id":"bad-lighting","label":"Bad lighting","polarity":"negative","kind":"quality","explainer":"Too dark, blown out, or harsh shadows, and it hurts the photo."}]};

  function note(event, extra) {
    var payload = {type: "tray", event: event};
    if (extra) Object.keys(extra).forEach(function (key) { payload[key] = extra[key]; });
    post(payload);
  }
  function catalog() {
    var remote = window.hotlineTagCatalog;
    if (remote && remote.tags && remote.tags.length) return remote;
    return defaults;
  }
  function likes() { return window.__hotlineLikes || {}; }
  function entry(id) {
    return likes()[id] || {liked: false, ts: 0, tags: {}, negatives: {}};
  }
  function likedNow(id) {
    if (entry(id).liked) return true;
    if (window.hotlinePhotoLiked && window.hotlinePhotoLiked(id)) return true;
    return selectedIds(id).length > 0 && positiveSelected(id);
  }
  function positiveSelected(id) {
    var tags = entry(id).tags || {};
    return Object.keys(tags).some(function (key) { return tags[key] && tags[key].on; });
  }
  function selectedIds(id) {
    var item = entry(id);
    var ids = [];
    function walk(map, prefix) {
      Object.keys(map || {}).forEach(function (key) {
        var choice = map[key];
        if (!choice || choice.on === false) return;
        ids.push(prefix + key);
        walk(choice.details, prefix + key + "/");
      });
    }
    walk(item.tags, "");
    walk(item.negatives, "");
    return ids;
  }
  function shownIds() {
    var node = document.getElementById("hotline-shown");
    try { return JSON.parse(node ? node.textContent : "[]") || []; } catch (e) { return []; }
  }
  function post(payload) {
    var text = JSON.stringify(payload);
    if (window.HotlineLikes && window.HotlineLikes.postMessage) {
      window.HotlineLikes.postMessage(text);
      return true;
    }
    if (window.chrome && window.chrome.webview) {
      window.chrome.webview.postMessage(text);
      return true;
    }
    return false;
  }
  function photoId() {
    var image = document.querySelector("#hl-lightbox .lb-image");
    return image ? (image.getAttribute("data-photo-id") || "") : "";
  }
  function lightboxOpen() {
    var box = document.getElementById("hl-lightbox");
    return !!(box && !box.classList.contains("lb-closed"));
  }
  function countOf(id) {
    var item = entry(id);
    var n = 0;
    function walk(map) {
      Object.keys(map || {}).forEach(function (key) {
        var choice = map[key];
        if (!choice || choice.on === false) return;
        n += 1;
        walk(choice.details);
      });
    }
    walk(item.tags);
    walk(item.negatives);
    return n;
  }
  function stop(event) {
    event.preventDefault();
    event.stopPropagation();
  }
  function hideTray(reason) {
    if (open) note("hide", {reason: reason || "hide", id: photoId(), liked: likedNow(photoId()), chips: selectedIds(photoId()).join(",")});
    open = false;
    expanded = null;
    if (tray) tray.classList.remove("open");
    paintButton();
  }
  function ensureStyle() {
    var style = document.getElementById("hotline-tag-tray-style");
    if (!style) {
      style = document.createElement("style");
      style.id = "hotline-tag-tray-style";
      (document.head || document.documentElement).appendChild(style);
    }
    style.textContent = [
      "#hl-tag-tray{position:fixed;left:0;right:0;bottom:0;z-index:2147483646;padding:8px 10px calc(10px + var(--hl-safe-bottom, 0px));",
      "background:linear-gradient(transparent, rgba(6,5,10,.92) 28%);transform:translateY(110%);transition:transform .22s ease;pointer-events:none;}",
      "#hl-tag-tray.open{transform:translateY(0);pointer-events:auto;}",
      "#hl-tag-tray,#hl-tag-tray *{touch-action:manipulation;}",
      "#hl-tag-tray .hl-tag-row,#hl-tag-tray .hl-tag-details{display:flex;flex-wrap:wrap;gap:8px;overflow:visible;padding:4px 2px;}",
      "#hl-lightbox #hl-tag-tray button,#hl-tag-tray button{flex:0 0 auto;border-radius:999px !important;border:1px solid #68FFA9;background:transparent;color:#EFE9F6;",
      "min-height:36px !important;height:auto !important;width:auto !important;max-width:none !important;padding:0 12px !important;font:400 13px/1 'Outfit',sans-serif;}",
      "#hl-lightbox #hl-tag-tray button.on,#hl-tag-tray button.on{background:#68FFA9 !important;border-color:#68FFA9 !important;color:#111 !important;}",
      "#hl-lightbox #hl-tag-tray button.neg,#hl-tag-tray button.neg{border-color:#FF6D35 !important;color:#FF6D35 !important;background:transparent;}",
      "#hl-lightbox #hl-tag-tray button.neg.on,#hl-tag-tray button.neg.on{background:#FF6D35 !important;border-color:#FF6D35 !important;color:#111 !important;}",
      "#hl-tag-tray button.muted{opacity:.7;border-color:rgba(239,233,246,.55) !important;color:#EFE9F6 !important;}",
      "#hl-tag-tray .hl-tag-explain{color:#EFE9F6;font:400 12px/1.35 'Outfit',sans-serif;padding:4px 6px 2px;}",
      "#hl-lightbox .lb-tags{width:40px !important;min-width:40px !important;max-width:40px !important;height:40px !important;padding:0 !important;border-radius:50% !important;font:600 20px/1 'JetBrains Mono',monospace !important;}",
      "#hl-lightbox .lb-tags.on{background:#F96EA2;border-color:#F96EA2;color:#1a0b14;}",
      "#hl-lightbox .lb-tags .lb-tags-count{font:600 10px/1 'JetBrains Mono',monospace !important;font-size:10px !important;margin-left:1px;}",
      "@media (max-width:999px){ #hl-lightbox .lb-prev,#hl-lightbox .lb-next{top:50% !important;bottom:auto !important;transform:translateY(-50%) !important;}}",
      "#hl-lightbox .lb-heart[aria-pressed='true'],.hl-heart[aria-pressed='true']{color:#F96EA2 !important;}"
    ].join("");
    return style;
  }
  function ensureTray() {
    document.querySelectorAll("#hl-tag-tray").forEach(function (node) {
      if (node.getAttribute("data-hotline-tray") !== "5") node.remove();
    });
    var box = document.getElementById("hl-lightbox") || document.body;
    if (tray && tray.isConnected && tray.parentElement === box) {
      tray.inert = false;
      return tray;
    }
    if (tray && tray.isConnected) tray.remove();
    tray = document.createElement("div");
    tray.id = "hl-tag-tray";
    tray.setAttribute("data-hotline-tray", "5");
    tray.innerHTML = '<div class="hl-tag-row"></div><div class="hl-tag-details"></div><div class="hl-tag-explain" hidden></div>';
    tray.addEventListener("pointerdown", stop);
    tray.addEventListener("pointerup", stop);
    tray.addEventListener("click", function (event) {
      stop(event);
      var button = event.target.closest("button");
      if (!button || !tray.contains(button)) return;
      if (button.getAttribute("data-role") === "not-quite") {
        mode = mode === "negative" ? "positive" : "negative";
        expanded = null;
        render();
        return;
      }
      var tagId = button.getAttribute("data-tag");
      var detailId = button.getAttribute("data-detail");
      if (detailId) toggleDetail(tagId, detailId);
      else if (tagId) toggleTag(tagId);
    });
    box.appendChild(tray);
    tray.inert = false;
    ensureStyle();
    return tray;
  }
  function defs(polarity) {
    return (catalog().tags || []).filter(function (tag) { return tag.polarity === polarity; });
  }
  function choiceMap(id, negative) {
    var item = entry(id);
    return negative ? (item.negatives || {}) : (item.tags || {});
  }
  function render() {
    ensureTray();
    var id = photoId();
    var row = tray.querySelector(".hl-tag-row");
    var details = tray.querySelector(".hl-tag-details");
    row.innerHTML = "";
    details.innerHTML = "";
    var negative = mode === "negative";
    defs(negative ? "negative" : "positive").forEach(function (tag) {
      var button = document.createElement("button");
      button.type = "button";
      button.setAttribute("data-tag", tag.id);
      button.textContent = tag.label + ((tag.details && tag.details.length) ? " ▾" : "");
      var on = !!(choiceMap(id, negative)[tag.id] && choiceMap(id, negative)[tag.id].on);
      if (on) button.classList.add("on");
      if (negative) button.classList.add("neg");
      row.appendChild(button);
    });
    var notQuite = document.createElement("button");
    notQuite.type = "button";
    notQuite.className = "muted";
    notQuite.setAttribute("data-role", "not-quite");
    notQuite.textContent = negative ? "Back" : "Not quite";
    row.appendChild(notQuite);
    if (expanded) {
      var parent = (catalog().tags || []).filter(function (tag) { return tag.id === expanded; })[0];
      var parentOn = parent && choiceMap(id, parent.polarity === "negative")[parent.id];
      if (parent && parentOn && parentOn.on) {
        (parent.details || []).forEach(function (detail) {
          var button = document.createElement("button");
          button.type = "button";
          button.setAttribute("data-tag", parent.id);
          button.setAttribute("data-detail", detail.id);
          button.textContent = detail.label;
          var on = !!(parentOn.details && parentOn.details[detail.id] && parentOn.details[detail.id].on);
          if (on) button.classList.add("on");
          if (parent.polarity === "negative") button.classList.add("neg");
          details.appendChild(button);
        });
      }
    }
    paintButton();
  }
  function openTray(nextMode, reason) {
    mode = nextMode || mode || "positive";
    expanded = null;
    open = true;
    render();
    ensureTray().classList.add("open");
    tray.inert = false;
    note("open", {reason: reason || "tags", mode: mode, id: photoId(), liked: likedNow(photoId()), chips: selectedIds(photoId()).join(",")});
  }
  function toggleTray() {
    if (!lightboxOpen()) return;
    if (open) hideTray("tags");
    else openTray(likedNow(photoId()) ? "positive" : "negative", "tags");
  }
  window.hotlineRefreshTagTray = function () {
    if (open) render();
    else paintButton();
  };
  window.hotlineApplyTagCatalog = function (next) {
    window.hotlineTagCatalog = next || defaults;
    if (open) render();
  };
  function remember(id, patch) {
    var all = likes();
    var item = entry(id);
    Object.keys(patch).forEach(function (key) { item[key] = patch[key]; });
    all[id] = item;
    window.__hotlineLikes = all;
  }
  function save(id, tags, negatives, liked) {
    remember(id, {tags: tags, negatives: negatives, liked: liked, ts: Date.now()});
    note("save", {id: id, liked: liked, chips: selectedIds(id).join(",")});
    post({type: "tags", id: id, tags: tags, negatives: negatives, liked: liked, ts: Date.now(), shown: shownIds()});
    if (open) render();
    else paintButton();
  }
  function toggleTag(tagId) {
    var id = photoId();
    if (!id) return;
    var tag = (catalog().tags || []).filter(function (item) { return item.id === tagId; })[0];
    if (!tag) return;
    var negative = tag.polarity === "negative";
    var item = entry(id);
    var tags = Object.assign({}, item.tags || {});
    var negatives = Object.assign({}, item.negatives || {});
    var map = negative ? negatives : tags;
    var current = map[tag.id];
    var turningOn = !(current && current.on);
    map[tag.id] = {on: turningOn, ts: Date.now(), details: turningOn ? ((current && current.details) || {}) : {}};
    if (!turningOn && expanded === tag.id) expanded = null;
    if (turningOn && tag.details && tag.details.length) expanded = tag.id;
    var liked = likedNow(id);
    if (!negative && turningOn && !liked) {
      liked = true;
      if (window.hotlineSetLiked) window.hotlineSetLiked(id, true);
      else post({type: "like", id: id, liked: true, ts: Date.now(), shown: shownIds()});
    }
    save(id, negative ? tags : map, negative ? map : negatives, liked);
  }
  function toggleDetail(tagId, detailId) {
    var id = photoId();
    if (!id) return;
    var parent = (catalog().tags || []).filter(function (tag) { return tag.id === tagId; })[0];
    if (!parent) return;
    var negative = parent.polarity === "negative";
    var item = entry(id);
    var tags = Object.assign({}, item.tags || {});
    var negatives = Object.assign({}, item.negatives || {});
    var map = negative ? negatives : tags;
    var current = Object.assign({on: true, ts: Date.now(), details: {}}, map[parent.id] || {});
    var details = Object.assign({}, current.details || {});
    var on = !(details[detailId] && details[detailId].on);
    details[detailId] = {on: on, ts: Date.now()};
    current.details = details;
    current.on = true;
    current.ts = Date.now();
    map[parent.id] = current;
    var liked = likedNow(id);
    if (!negative && !liked) {
      liked = true;
      if (window.hotlineSetLiked) window.hotlineSetLiked(id, true);
    }
    save(id, negative ? tags : map, negative ? map : negatives, liked);
  }
  function paintButton() {
    ensureStyle();
    var button = document.querySelector("#hl-lightbox .lb-tags");
    if (!button) return;
    var id = photoId();
    var count = id ? countOf(id) : 0;
    button.innerHTML = "#<span class=\"lb-tags-count\">" + (count ? String(count) : "") + "</span>";
    button.classList.toggle("on", count > 0);
    button.setAttribute("aria-pressed", open ? "true" : "false");
  }
  function ensureButton() {
    ensureStyle();
    var actions = document.querySelector("#hl-lightbox .lb-actions");
    var heart = document.querySelector("#hl-lightbox .lb-heart");
    if (!actions || !heart) return;
    var button = actions.querySelector(".lb-tags");
    if (button && button.getAttribute("data-hotline-tags") !== "5") {
      button.remove();
      button = null;
    }
    if (!button) {
      button = document.createElement("button");
      button.type = "button";
      button.className = "lb-tags";
      button.setAttribute("aria-label", "Tags");
      button.setAttribute("data-hotline-tags", "5");
      button.addEventListener("click", function (event) {
        stop(event);
        toggleTray();
      });
      heart.insertAdjacentElement("afterend", button);
    }
    paintButton();
  }
  document.addEventListener("keydown", function (event) {
    if (!lightboxOpen()) return;
    if (event.key === "t" || event.key === "T") toggleTray();
  });
  var lastSrc = "";
  var lastClosed = true;
  ensureStyle();
  setInterval(function () {
    ensureButton();
    var box = document.getElementById("hl-lightbox");
    var closed = !box || box.classList.contains("lb-closed");
    if (closed && !lastClosed) hideTray("lightbox");
    lastClosed = closed;
    if (tray) tray.inert = false;
    var image = document.querySelector("#hl-lightbox .lb-image");
    var src = image ? image.getAttribute("src") : "";
    if (!closed && src && lastSrc && src !== lastSrc && open) {
      expanded = null;
      mode = likedNow(photoId()) ? mode : "negative";
      render();
      note("refresh", {id: photoId(), liked: likedNow(photoId())});
    }
    if (src) lastSrc = src;
  }, 200);
})();

''';
