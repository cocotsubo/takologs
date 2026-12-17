(function () {
  var ID = "tl-app-banner";
  var T = {
    fr: { k: "Nouveau · version 50.0", t: "L’app TakoLogs est disponible sur iOS et Android", b: "Ton journal, l’encyclopédie et la réduction des risques dans une vraie app, avec ta session en direct sur l’écran verrouillé.", i: "Télécharger pour iPhone", a: "Télécharger pour Android", g: "Guide d’installation" },
    en: { k: "New · version 50.0", t: "The TakoLogs app is available on iOS and Android", b: "Your journal, the encyclopedia and harm reduction in a real app, with your live session on the lock screen.", i: "Download for iPhone", a: "Download for Android", g: "Install guide" }
  };
  function lang() {
    try { var l = localStorage.getItem("takologs-lang"); if (l === "fr" || l === "en") return l; } catch (e) {}
    var h = (document.documentElement.getAttribute("lang") || navigator.language || "fr").toLowerCase();
    return h.indexOf("fr") === 0 ? "fr" : "en";
  }
  function isHome() {
    var h = location.hash;
    return location.pathname === "/" && (h === "" || h === "#" || h === "#/");
  }
  var APPLE = '<svg viewBox="0 0 24 24" width="16" height="16" fill="currentColor" aria-hidden="true"><path d="M16.37 12.62c-.02-2.2 1.8-3.26 1.88-3.31-1.02-1.5-2.62-1.7-3.19-1.72-1.36-.14-2.65.8-3.34.8-.69 0-1.75-.78-2.88-.76-1.48.02-2.85.86-3.61 2.19-1.54 2.67-.39 6.62 1.11 8.79.73 1.06 1.6 2.25 2.75 2.2 1.1-.04 1.52-.71 2.85-.71 1.33 0 1.71.71 2.88.69 1.19-.02 1.94-1.08 2.67-2.14.84-1.23 1.19-2.42 1.21-2.48-.03-.01-2.31-.89-2.33-3.55zM14.2 6.16c.61-.74 1.02-1.76.91-2.78-.88.04-1.94.58-2.57 1.32-.56.65-1.06 1.69-.92 2.69.98.08 1.98-.5 2.58-1.23z"/></svg>';
  var ANDROID = '<svg viewBox="0 0 24 24" width="16" height="16" fill="currentColor" aria-hidden="true"><path d="M17.6 9.48l1.84-3.18a.38.38 0 0 0-.66-.38l-1.86 3.22a11.5 11.5 0 0 0-9.84 0L5.22 5.92a.38.38 0 0 0-.66.38L6.4 9.48A10.8 10.8 0 0 0 1 18h22a10.8 10.8 0 0 0-5.4-8.52zM7 15.25a1.25 1.25 0 1 1 0-2.5 1.25 1.25 0 0 1 0 2.5zm10 0a1.25 1.25 0 1 1 0-2.5 1.25 1.25 0 0 1 0 2.5z"/></svg>';
  var DL = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 3v12m0 0-5-5m5 5 5-5M5 21h14"/></svg>';
  var CSS =
    "#tl-app-banner{box-sizing:border-box;width:100%;margin:0 0 1rem;display:flex;align-items:center;gap:22px;padding:22px 26px;border-radius:24px;font-family:inherit;" +
    "background:rgba(255,255,255,.5);border:1px solid rgba(255,255,255,.75);box-shadow:0 1px 0 rgba(255,255,255,.6) inset,0 12px 40px rgba(80,55,20,.14);backdrop-filter:blur(22px) saturate(170%);-webkit-backdrop-filter:blur(22px) saturate(170%);color:#3b2a14}" +
    "html.dark #tl-app-banner{background:rgba(255,255,255,.06);border-color:rgba(255,255,255,.14);box-shadow:0 1px 0 rgba(255,255,255,.1) inset,0 16px 50px rgba(0,0,0,.45);color:#f3e6cf}" +
    "#tl-app-banner .tlab-ico{flex:none;width:76px;height:76px;border-radius:21px;background:linear-gradient(180deg,#dab685,#b0854f);display:grid;place-items:center;box-shadow:0 10px 26px rgba(176,133,79,.35)}" +
    "#tl-app-banner .tlab-txt{flex:1;min-width:0}" +
    "#tl-app-banner .tlab-k{margin:0;font-size:11px;font-weight:600;letter-spacing:.02em;color:#c8964f}" +
    "#tl-app-banner .tlab-t{margin:4px 0 0;font-size:22px;line-height:1.2;font-weight:700}" +
    "#tl-app-banner .tlab-b{margin:6px 0 0;font-size:14px;opacity:.78}" +
    "#tl-app-banner .tlab-btns{margin-top:14px;display:flex;flex-wrap:wrap;gap:8px}" +
    "#tl-app-banner a{display:inline-flex;align-items:center;gap:8px;padding:10px 16px;border-radius:999px;font-size:14px;font-weight:600;text-decoration:none;transition:transform .15s}" +
    "#tl-app-banner a:hover{transform:scale(1.04)}" +
    "#tl-app-banner a.tlab-p{background:#c8964f;color:#fff;box-shadow:0 8px 22px rgba(200,150,79,.3)}" +
    "#tl-app-banner a.tlab-s{background:rgba(255,255,255,.35);border:1px solid rgba(255,255,255,.6);color:inherit}" +
    "html.dark #tl-app-banner a.tlab-s{background:rgba(255,255,255,.06);border-color:rgba(255,255,255,.16)}" +
    "@media (max-width:640px){#tl-app-banner{flex-direction:column;text-align:center;padding:20px 18px;gap:14px;width:auto;margin:0 16px 1rem}#tl-app-banner .tlab-btns{justify-content:center}#tl-app-banner .tlab-t{font-size:19px}}";
  function build() {
    var s = T[lang()];
    var el = document.createElement("section");
    el.id = ID;
    el.setAttribute("aria-label", s.t);
    el.innerHTML =
      '<div class="tlab-ico"><svg viewBox="0 0 1024 1024" width="52" height="52" aria-hidden="true"><path d="M182 657C240 652 282 566 332 462C384 356 420 300 474 300C546 302 592 372 642 452C702 548 762 626 843 648" fill="none" stroke="#fff" stroke-width="70" stroke-linecap="round"/></svg></div>' +
      '<div class="tlab-txt"><p class="tlab-k">' + s.k + '</p><h2 class="tlab-t">' + s.t + '</h2><p class="tlab-b">' + s.b + "</p>" +
      '<div class="tlab-btns"><a class="tlab-p" href="/app/#ios">' + APPLE + s.i + '</a><a class="tlab-p" href="/app/#android">' + ANDROID + s.a + '</a><a class="tlab-s" href="/app/#installer">' + DL + s.g + "</a></div></div>";
    return el;
  }
  function css() {
    if (document.getElementById(ID + "-css")) return;
    var st = document.createElement("style");
    st.id = ID + "-css";
    st.textContent = CSS;
    document.head.appendChild(st);
  }
  var busy = false;
  function place() {
    if (busy) return;
    busy = true;
    try {
      var ex = document.getElementById(ID);
      if (!isHome()) { if (ex) ex.remove(); return; }
      var main = document.querySelector("main");
      var h1 = main && main.querySelector("h1");
      if (!h1) return;
      var card = null, links = main.querySelectorAll("a[href]");
      for (var i = 0; i < links.length; i++) {
        if ((h1.compareDocumentPosition(links[i]) & 4) && links[i].id !== ID && !links[i].closest("#" + ID)) { card = links[i]; break; }
      }
      if (!card) return;
      var hero = h1;
      while (hero.parentElement && !hero.parentElement.contains(card)) hero = hero.parentElement;
      if (!hero.parentElement || hero === main) return;
      if (ex && ex.previousElementSibling === hero) {
        if (ex.getAttribute("data-l") !== lang()) { ex.remove(); } else return;
      } else if (ex) ex.remove();
      css();
      var b = build();
      b.setAttribute("data-l", lang());
      hero.insertAdjacentElement("afterend", b);
    } catch (e) {
    } finally { busy = false; }
  }
  var t;
  function soon() { clearTimeout(t); t = setTimeout(place, 60); }
  function start() {
    try { new MutationObserver(soon).observe(document.body, { childList: true, subtree: true }); } catch (e) {}
    window.addEventListener("hashchange", soon);
    place();
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start); else start();
})();
