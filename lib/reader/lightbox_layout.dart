/// Runtime lightbox layout for issues already on MEGA.
/// Keeps the close button visible and stops the top row from wrapping.
const hotlineLightboxLayoutPatch = r'''
(function () {
  if (window.__hotlineLightboxLayout) return;
  window.__hotlineLightboxLayout = true;

  function apply() {
    var box = document.getElementById("hl-lightbox");
    if (!box) return false;
    var style = document.getElementById("hotline-lightbox-layout");
    if (!style) {
      style = document.createElement("style");
      style.id = "hotline-lightbox-layout";
      style.textContent = [
        "#hl-lightbox .lb-top{display:flex;align-items:center;gap:8px;flex-wrap:nowrap;}",
        "#hl-lightbox .lb-count{white-space:nowrap;flex:0 0 auto;}",
        "#hl-lightbox .lb-actions{display:flex;align-items:center;gap:6px;margin-left:auto;flex:0 0 auto;}",
        "#hl-lightbox .lb-close{flex:0 0 auto;}",
        "#hl-lightbox .lb-original,#hl-lightbox .lb-splash{white-space:nowrap;}",
        "@media (max-width:520px){",
        "#hl-lightbox .lb-top{padding:8px;gap:8px;}",
        "#hl-lightbox .lb-actions{gap:8px !important;}",
        "#hl-lightbox .lb-heart,#hl-lightbox .lb-splash,#hl-lightbox .lb-original,#hl-lightbox .lb-zoom,#hl-lightbox .lb-close{",
        "box-sizing:border-box !important;display:inline-flex !important;align-items:center !important;justify-content:center !important;",
        "width:40px !important;height:40px !important;min-width:40px !important;min-height:40px !important;max-width:40px !important;",
        "padding:0 !important;margin:0 !important;border-radius:50% !important;line-height:1 !important;flex:0 0 40px !important;}",
        "#hl-lightbox .lb-original,#hl-lightbox .lb-splash{font-size:0 !important;letter-spacing:0 !important;}",
        "#hl-lightbox .lb-original::after,#hl-lightbox .lb-splash::after{display:block;font-size:18px !important;line-height:1 !important;}",
        "#hl-lightbox .lb-original::after{content:'↗';}",
        "#hl-lightbox .lb-splash::after{content:'▣';}",
        "#hl-lightbox .lb-prev,#hl-lightbox .lb-next{top:50% !important;bottom:auto !important;transform:translateY(-50%) !important;}",
        "}"
      ].join("");
      document.head.appendChild(style);
    }
    var bottom = box.querySelector(".lb-bottom");
    var count = box.querySelector(".lb-count");
    if (bottom && count && count.parentElement !== bottom) {
      bottom.insertBefore(count, bottom.firstChild);
    }
    var original = box.querySelector(".lb-original");
    if (original) {
      original.setAttribute("aria-label", "Open original");
      original.title = "Open original";
    }
    var splash = box.querySelector(".lb-splash");
    if (splash) {
      splash.setAttribute("aria-label", "Set as splash");
      splash.title = "Set as splash";
    }
    return true;
  }

  if (!apply()) {
    var tries = 0;
    var timer = setInterval(function () {
      tries += 1;
      if (apply() || tries > 40) clearInterval(timer);
    }, 100);
  }
})();
''';
