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
        "#hl-lightbox .lb-top{padding:8px;gap:6px;}",
        "#hl-lightbox .lb-original,#hl-lightbox .lb-splash{width:40px;min-width:40px;height:40px;min-height:40px;padding:0;border-radius:50%;font-size:0;}",
        "#hl-lightbox .lb-original::after{content:'↗';font-size:18px;}",
        "#hl-lightbox .lb-splash::after{content:'▣';font-size:16px;}",
        "#hl-lightbox button{width:40px;height:40px;}",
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
