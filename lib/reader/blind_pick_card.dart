/// Rating card and Callback notices injected into every issue.
const hotlineBlindPickScript = r'''
(function () {
  if (window.__hotlineBlindPick === 1) return;
  window.__hotlineBlindPick = 1;

  function post(payload) {
    var text = JSON.stringify(payload);
    if (window.HotlineLikes && window.HotlineLikes.postMessage) {
      window.HotlineLikes.postMessage(text);
      return;
    }
    if (window.chrome && window.chrome.webview) {
      window.chrome.webview.postMessage(text);
    }
  }
  function photoId() {
    var marked = window.hotlineBlindPickId || "";
    if (marked) return marked;
    try {
      if (typeof blindPick === "string") return blindPick;
    } catch (e) {}
    return "";
  }
  function ensureStyle() {
    if (document.getElementById("hotline-blind-pick-style")) return;
    var style = document.createElement("style");
    style.id = "hotline-blind-pick-style";
    style.textContent = [
      "#hl-blind-pick{margin:28px auto 40px;max-width:520px;padding:18px 16px 16px;border:1px solid rgba(249,110,162,.45);",
      "background:rgba(20,12,36,.92);color:#EFE9F6;text-align:center;}",
      "#hl-blind-pick h2{margin:0 0 6px;font:400 18px/1.2 Michroma,sans-serif;letter-spacing:.04em;}",
      "#hl-blind-pick p{margin:0 0 12px;font:400 13px/1.4 'JetBrains Mono',monospace;}",
      "#hl-blind-pick .hl-blind-rates{display:flex;justify-content:center;gap:8px;}",
      "#hl-blind-pick button{width:44px;height:44px;border-radius:50%;border:1px solid rgba(239,233,246,.45);",
      "background:transparent;color:#EFE9F6;font:400 16px/1 Michroma,sans-serif;}",
      "#hl-blind-pick button.on{background:#F96EA2;border-color:#F96EA2;color:#1a0b14;}",
      "#hl-callback-notice,#hl-callback-toast{position:fixed;left:50%;transform:translateX(-50%);z-index:2147483647;",
      "max-width:min(92vw,420px);padding:10px 14px;background:#1a0b14;color:#F96EA2;border:1px solid #F96EA2;",
      "font:400 13px/1.35 'JetBrains Mono',monospace;text-align:center;}",
      "#hl-callback-notice{top:12px;}",
      "#hl-callback-toast{bottom:18px;}"
    ].join("");
    document.head.appendChild(style);
  }
  function paint(rating) {
    var card = document.getElementById("hl-blind-pick");
    if (!card) return;
    card.querySelectorAll("button").forEach(function (button) {
      var value = Number(button.getAttribute("data-rating"));
      button.classList.toggle("on", value === rating);
      button.setAttribute("aria-pressed", value === rating ? "true" : "false");
    });
  }
  function ensureCard() {
    var id = photoId();
    if (!id) return;
    ensureStyle();
    var card = document.getElementById("hl-blind-pick");
    if (!card) {
      card = document.createElement("section");
      card.id = "hl-blind-pick";
      card.innerHTML = "<h2>Blind Pick</h2><p>How well did this photo fit?</p><div class=\"hl-blind-rates\"></div>";
      var row = card.querySelector(".hl-blind-rates");
      for (var n = 1; n <= 5; n++) {
        var button = document.createElement("button");
        button.type = "button";
        button.setAttribute("data-rating", String(n));
        button.setAttribute("aria-label", "Rate " + n);
        button.textContent = String(n);
        button.addEventListener("click", function (event) {
          event.preventDefault();
          event.stopPropagation();
          var rating = Number(event.currentTarget.getAttribute("data-rating"));
          paint(rating);
          post({type: "blindPick", photoId: photoId(), rating: rating, ts: Date.now()});
        });
        row.appendChild(button);
      }
      document.body.appendChild(card);
    }
    paint(window.hotlineBlindPickRating || 0);
  }
  window.hotlineApplyBlindPick = function (rating) {
    window.hotlineBlindPickRating = rating || 0;
    ensureCard();
  };
  window.hotlineShowCallbackToast = function (text) {
    ensureStyle();
    var toast = document.getElementById("hl-callback-toast");
    if (!toast) {
      toast = document.createElement("div");
      toast.id = "hl-callback-toast";
      document.body.appendChild(toast);
    }
    toast.textContent = text;
    toast.hidden = false;
    clearTimeout(window.__hotlineToastTimer);
    window.__hotlineToastTimer = setTimeout(function () { toast.hidden = true; }, 2600);
  };
  window.hotlineShowCallbackNotice = function (text) {
    ensureStyle();
    var notice = document.getElementById("hl-callback-notice");
    if (!text) {
      if (notice) notice.remove();
      return;
    }
    if (!notice) {
      notice = document.createElement("div");
      notice.id = "hl-callback-notice";
      document.body.appendChild(notice);
    }
    notice.textContent = text;
  };
  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", ensureCard);
  } else {
    ensureCard();
  }
})();
''';
