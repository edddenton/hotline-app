/// Tag tray injected into every issue, including issues built before 1.1.
const hotlineTagTrayScript = r'''

(function () {
  if (window.__hotlineTagTray === 2) return;
  window.__hotlineTagTray = 2;

  var tray = null;
  var hideTimer = null;
  var mode = "positive";
  var expanded = null;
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
  function likes() {
    return window.__hotlineLikes || {};
  }
  function entry(id) {
    var saved = likes()[id];
    if (saved) return saved;
    return {liked: false, ts: 0, tags: {}, negatives: {}};
  }
  function likedNow(id) {
    if (window.hotlinePhotoLiked) return !!window.hotlinePhotoLiked(id);
    var heart = document.querySelector("#hl-lightbox .lb-heart");
    if (heart && heart.getAttribute("aria-pressed") === "true") return true;
    return !!entry(id).liked;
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
  function scheduleHide() {
    clearTimeout(hideTimer);
    hideTimer = setTimeout(function () { hideTray("timeout"); }, 4000);
  }
  function hideTray(reason) {
    if (tray && tray.classList.contains("open")) note("hide", {reason: reason || "hide", id: photoId()});
    if (tray) tray.classList.remove("open");
    expanded = null;
  }
  function ensureTray() {
    var existing = document.getElementById("hl-tag-tray");
    if (existing && existing.getAttribute("data-hotline-tray") !== "2") existing.remove();
    if (tray && tray.isConnected) return tray;
    tray = document.createElement("div");
    tray.id = "hl-tag-tray";
    tray.setAttribute("data-hotline-tray", "2");
    tray.innerHTML = '<div class="hl-tag-row"></div><div class="hl-tag-details"></div><div class="hl-tag-explain" hidden></div>';
    document.body.appendChild(tray);
    var style = document.getElementById("hotline-tag-tray-style");
    if (!style) {
      style = document.createElement("style");
      style.id = "hotline-tag-tray-style";
      document.head.appendChild(style);
    }
    style.textContent = [
      "#hl-tag-tray{position:fixed;left:0;right:0;bottom:0;z-index:2147483646;padding:8px 10px calc(10px + var(--hl-safe-bottom, 0px));",
      "background:linear-gradient(transparent, rgba(6,5,10,.92) 28%);transform:translateY(110%);transition:transform .22s ease;pointer-events:none;}",
      "#hl-tag-tray.open{transform:translateY(0);pointer-events:auto;}",
      "#hl-tag-tray .hl-tag-row,#hl-tag-tray .hl-tag-details{display:flex;gap:8px;overflow-x:auto;padding:4px 2px;}",
      "#hl-tag-tray button{flex:0 0 auto;border-radius:999px;border:1px solid rgba(239,233,246,.55);background:transparent;color:#EFE9F6;",
      "min-height:36px;padding:0 12px;font:400 13px/1 'Outfit',sans-serif;width:auto;height:auto;}",
      "#hl-tag-tray button.on{background:#F96EA2;border-color:#F96EA2;color:#1a0b14;}",
      "#hl-tag-tray button.neg{border-color:rgba(255,120,120,.7);color:#ffd0d0;}",
      "#hl-tag-tray button.neg.on{background:#8a3038;border-color:#8a3038;color:#fff;}",
      "#hl-tag-tray button.muted{opacity:.7;}",
      "#hl-tag-tray .hl-tag-explain{color:#EFE9F6;font:400 12px/1.35 'Outfit',sans-serif;padding:4px 6px 2px;}",
      ".hl-tag-count{margin-left:4px;font-size:11px;color:#F96EA2;}",
      "#hl-lightbox .lb-heart[aria-pressed='true'],.hl-heart[aria-pressed='true']{color:#F96EA2 !important;}"
    ].join("");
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
      button.textContent = tag.label + ((tag.details && tag.details.length) ? " ▾" : "");
      var on = !!(choiceMap(id, negative)[tag.id] && choiceMap(id, negative)[tag.id].on);
      if (on) button.classList.add("on");
      if (negative) button.classList.add("neg");
      button.addEventListener("click", function () { toggleTag(tag, negative); });
      button.addEventListener("contextmenu", function (event) {
        event.preventDefault();
        showExplainer(tag.explainer);
      });
      var press = null;
      button.addEventListener("pointerdown", function () {
        press = setTimeout(function () { showExplainer(tag.explainer); }, 450);
      });
      button.addEventListener("pointerup", function () { clearTimeout(press); });
      row.appendChild(button);
    });
    var notQuite = document.createElement("button");
    notQuite.type = "button";
    notQuite.className = "muted";
    notQuite.textContent = negative ? "Back" : "Not quite";
    notQuite.addEventListener("click", function () {
      mode = negative ? "positive" : "negative";
      expanded = null;
      render();
      scheduleHide();
    });
    row.appendChild(notQuite);
    if (expanded) {
      var parent = (catalog().tags || []).filter(function (tag) { return tag.id === expanded; })[0];
      var parentOn = parent && choiceMap(id, parent.polarity === "negative")[parent.id];
      if (parent && parentOn && parentOn.on) {
        (parent.details || []).forEach(function (detail) {
          var button = document.createElement("button");
          button.type = "button";
          button.textContent = detail.label;
          var on = !!(parentOn.details && parentOn.details[detail.id] && parentOn.details[detail.id].on);
          if (on) button.classList.add("on");
          if (parent.polarity === "negative") button.classList.add("neg");
          button.addEventListener("click", function () { toggleDetail(parent, detail); });
          details.appendChild(button);
        });
      }
    }
    paintCounts();
  }
  function showExplainer(text) {
    var node = tray.querySelector(".hl-tag-explain");
    node.hidden = !text;
    node.textContent = text || "";
    scheduleHide();
  }
  function openTray(nextMode, reason) {
    mode = nextMode || "positive";
    expanded = null;
    render();
    ensureTray().classList.add("open");
    note("open", {reason: reason || "open", mode: mode, id: photoId(), chips: tray.querySelectorAll("button").length});
    scheduleHide();
  }
  window.hotlineApplyTagCatalog = function (next) {
    window.hotlineTagCatalog = next || defaults;
    if (tray && tray.classList.contains("open")) render();
  };
  function save(id, tags, negatives) {
    var all = likes();
    var item = entry(id);
    item.tags = tags;
    item.negatives = negatives;
    all[id] = item;
    window.__hotlineLikes = all;
    note("save", {id: id});
    post({type: "tags", id: id, tags: tags, negatives: negatives, ts: Date.now(), shown: shownIds()});
    render();
    scheduleHide();
  }
  function toggleTag(tag, negative) {
    var id = photoId();
    if (!id) return;
    var item = entry(id);
    var tags = Object.assign({}, item.tags || {});
    var negatives = Object.assign({}, item.negatives || {});
    var map = negative ? negatives : tags;
    var current = map[tag.id];
    var turningOn = !(current && current.on);
    map[tag.id] = {on: turningOn, ts: Date.now(), details: turningOn ? ((current && current.details) || {}) : {}};
    if (!turningOn && expanded === tag.id) expanded = null;
    if (turningOn && tag.details && tag.details.length) expanded = tag.id;
    if (negative) negatives = map; else tags = map;
    save(id, tags, negatives);
  }
  function toggleDetail(parent, detail) {
    var id = photoId();
    if (!id) return;
    var item = entry(id);
    var tags = Object.assign({}, item.tags || {});
    var negatives = Object.assign({}, item.negatives || {});
    var negative = parent.polarity === "negative";
    var map = negative ? negatives : tags;
    var current = Object.assign({on: true, ts: Date.now(), details: {}}, map[parent.id] || {});
    var details = Object.assign({}, current.details || {});
    var on = !(details[detail.id] && details[detail.id].on);
    details[detail.id] = {on: on, ts: Date.now()};
    current.details = details;
    current.on = true;
    current.ts = Date.now();
    map[parent.id] = current;
    if (negative) negatives = map; else tags = map;
    save(id, tags, negatives);
  }
  function paintCounts() {
    var heart = document.querySelector("#hl-lightbox .lb-heart");
    if (!heart) return;
    var id = photoId();
    var count = id ? countOf(id) : 0;
    var badge = heart.querySelector(".hl-tag-count");
    if (!badge) {
      badge = document.createElement("span");
      badge.className = "hl-tag-count";
      heart.appendChild(badge);
    }
    badge.textContent = count ? String(count) : "";
    badge.onclick = function (event) {
      if (!count) return;
      event.preventDefault();
      event.stopPropagation();
      openTray(likedNow(id) ? "positive" : "negative", "count");
    };
  }
  function bindHeart() {
    var heart = document.querySelector("#hl-lightbox .lb-heart");
    if (!heart || heart.getAttribute("data-hotline-tray") === "2") return;
    heart.setAttribute("data-hotline-tray", "2");
    var timer = null;
    var longPress = false;
    heart.addEventListener("pointerdown", function () {
      longPress = false;
      timer = setTimeout(function () {
        longPress = true;
        note("request", {reason: "long-press", id: photoId()});
        openTray("negative", "long-press");
      }, 480);
    });
    heart.addEventListener("pointerup", function () { clearTimeout(timer); });
    heart.addEventListener("pointercancel", function () { clearTimeout(timer); });
    heart.addEventListener("click", function (event) {
      if (longPress) {
        event.preventDefault();
        event.stopImmediatePropagation();
        longPress = false;
        return;
      }
      setTimeout(function () {
        var id = photoId();
        note("request", {reason: "heart", id: id, liked: likedNow(id)});
        if (id && likedNow(id)) openTray("positive", "heart");
        else hideTray("unlike");
      }, 0);
    }, true);
  }
  document.addEventListener("keydown", function (event) {
    var box = document.getElementById("hl-lightbox");
    if (!box || box.classList.contains("lb-closed")) return;
    if (event.key === "t" || event.key === "T") openTray("positive", "key");
    if (event.key === "n" || event.key === "N") openTray("negative", "key");
  });
  var lastSrc = "";
  setInterval(function () {
    bindHeart();
    paintCounts();
    var image = document.querySelector("#hl-lightbox .lb-image");
    var src = image ? image.getAttribute("src") : "";
    if (src && lastSrc && src !== lastSrc) hideTray("swipe");
    if (src) lastSrc = src;
  }, 250);
})();

''';
