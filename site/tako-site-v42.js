/* ==========================================================================
   TakoLogs 51.4 — site aligné sur l'app (iOS / Android 51.x)

   - Logo « Courbe » de l'app partout (barre, pied de page, démarrage)
   - Top-bar Liquid Glass : transparente en haut de page, verre au défilement
     (même comportement que la page de téléchargement /app/)
   - Pages reprises de l'app, 100 % locales (rien n'est envoyé au serveur) :
       #/sevrage     Sevrage et objectifs
       #/traitements Traitements (pharmacie) + rappels
       #/takoday     TakoDay : ton résumé (hier, 7 j, 30 j, année)
       #/tolerance   Tolérance par substance
       #/rapport     Rapport pour ton médecin (imprimable / PDF)
   - Bloc d'accueil « Les outils de l'app » + liens dans le menu Plus / tiroir
   - Carte « Mises à jour » de l'accueil à jour (elle affichait 37.3)
   ========================================================================== */
(function () {
  "use strict";
  var SITE_VERSION = "51.4";
  var APP_VERSION = "51.4";

  /* ---------- outils ---------- */
  function lang() {
    try { var l = localStorage.getItem("takologs-lang"); if (l === "fr" || l === "en") return l; } catch (e) {}
    var h = (document.documentElement.getAttribute("lang") || navigator.language || "fr").toLowerCase();
    return h.indexOf("fr") === 0 ? "fr" : "en";
  }
  function L(fr, en) { return lang() === "fr" ? fr : en; }
  function esc(v) {
    return String(v == null ? "" : v).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;");
  }
  function uid() { return Date.now().toString(36) + Math.random().toString(36).slice(2, 8); }
  function load(key, def) { try { var v = localStorage.getItem(key); return v ? JSON.parse(v) : def; } catch (e) { return def; } }
  function save(key, val) { try { localStorage.setItem(key, JSON.stringify(val)); } catch (e) {} }
  function dayStart(d) { var x = new Date(d); x.setHours(0, 0, 0, 0); return x; }
  function daysBetween(a, b) { return Math.round((dayStart(b) - dayStart(a)) / 86400000); }
  function ymd(d) { var x = new Date(d); return x.getFullYear() + "-" + String(x.getMonth() + 1).padStart(2, "0") + "-" + String(x.getDate()).padStart(2, "0"); }
  function fmtDate(d, withTime) {
    var x = new Date(d); if (isNaN(x)) return "";
    var o = { day: "numeric", month: "long", year: "numeric" };
    if (withTime) { o.hour = "2-digit"; o.minute = "2-digit"; }
    try { return x.toLocaleDateString(lang() === "fr" ? "fr-FR" : "en-GB", o); } catch (e) { return x.toDateString(); }
  }
  function plural(n, fr1, frN, en1, enN) { return n + " " + (lang() === "fr" ? (n > 1 ? frN : fr1) : (n === 1 ? en1 : enN)); }

  /* ---------- journal (lecture seule, même stockage que l'app web) ---------- */
  function journal() {
    var key = "takologs-ftp-journal";
    try {
      var s = localStorage.getItem("takologs-ftp-session");
      var id = s ? JSON.parse(s).id : null;
      if (id && localStorage.getItem(key + ":" + id)) key = key + ":" + id;
    } catch (e) {}
    var j = load(key, null) || {};
    return { experiences: Array.isArray(j.experiences) ? j.experiences : [], tolerance: Array.isArray(j.tolerance) ? j.tolerance : [] };
  }
  function allIngestions() {
    var out = [], ex = journal().experiences;
    for (var i = 0; i < ex.length; i++) {
      var ing = ex[i].ingestions || [];
      for (var k = 0; k < ing.length; k++) {
        var g = ing[k]; if (!g || !g.substanceName) continue;
        var t = new Date(g.ingestionTime || ex[i].experienceDate);
        if (isNaN(t)) continue;
        out.push({ name: String(g.substanceName).trim(), time: t, dose: g.dose, unit: g.doseUnit || g.unit || "", route: g.route || "", exp: ex[i].id });
      }
    }
    out.sort(function (a, b) { return a.time - b.time; });
    return out;
  }
  function substanceNames() {
    var seen = {}, out = [], ing = allIngestions();
    for (var i = ing.length - 1; i >= 0; i--) { var k = ing[i].name.toLowerCase(); if (!seen[k]) { seen[k] = 1; out.push(ing[i].name); } }
    return out;
  }

  /* ---------- icônes (traits, 24 px) ---------- */
  var ICO = {
    leaf: '<path d="M11 20A7 7 0 0 1 9.8 6.1C15.5 5 17 4.48 19 2c1 2 2 4.18 2 8 0 5.5-4.78 10-10 10Z"/><path d="M2 21c0-3 1.85-5.36 5.08-6C9.5 14.52 12 13 13 12"/>',
    pill: '<path d="m10.5 20.5 10-10a4.95 4.95 0 1 0-7-7l-10 10a4.95 4.95 0 1 0 7 7Z"/><path d="m8.5 8.5 7 7"/>',
    sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41"/>',
    gauge: '<path d="m12 14 4-4"/><path d="M3.34 19a10 10 0 1 1 17.32 0"/>',
    doc: '<path d="M15 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7Z"/><path d="M14 2v4a2 2 0 0 0 2 2h4"/><path d="M9 13h6M9 17h4"/>',
    phone: '<rect x="5" y="2" width="14" height="20" rx="3"/><path d="M12 18h.01"/>'
  };
  function icon(name, cls) {
    return '<svg class="' + (cls || "") + '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + ICO[name] + "</svg>";
  }

  /* ---------- logo « Courbe » ---------- */
  var CURVE = "M182 657C240 652 282 566 332 462C384 356 420 300 474 300C546 302 592 372 642 452C702 548 762 626 843 648";
  var gid = 0;
  function markInner() {
    var id = "tl42g" + (++gid);
    return '<defs><linearGradient id="' + id + '" x1="0" y1="0" x2="0" y2="1"><stop offset="0" class="tl-g1"/><stop offset="1" class="tl-g2"/></linearGradient></defs>' +
      '<rect width="1024" height="1024" rx="230" fill="url(#' + id + ')"/>' +
      '<path class="tl-curve" d="' + CURVE + '"/>';
  }
  function swapLogos() {
    var marks = document.querySelectorAll("svg.tako-mark:not([data-tl-v42])");
    for (var i = 0; i < marks.length; i++) {
      var s = marks[i];
      s.setAttribute("viewBox", "0 0 1024 1024");
      s.setAttribute("data-tl-v42", "1");
      s.classList.add("tl-icon");
      s.innerHTML = markInner();
    }
  }

  /* L'app web redessinait le favicon (ancien logo) à la teinte choisie : on garde la teinte, avec la Courbe */
  var lastFav = "";
  function favicon() {
    try {
      var hue = parseFloat(getComputedStyle(document.documentElement).getPropertyValue("--accent-h")) || 36;
      var mono = document.documentElement.classList.contains("mono");
      var top = mono ? "#8a8a8a" : "hsl(" + hue + ",52%,69%)", bot = mono ? "#3a3a3a" : "hsl(" + hue + ",38%,50%)";
      var svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024"><defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="' + top + '"/><stop offset="1" stop-color="' + bot + '"/></linearGradient></defs><rect width="1024" height="1024" rx="230" fill="url(#g)"/><path d="' + CURVE + '" fill="none" stroke="#fff" stroke-width="70" stroke-linecap="round"/></svg>';
      var href = "data:image/svg+xml," + encodeURIComponent(svg);
      var links = document.querySelectorAll('link[rel="icon"]');
      if (!links.length) { var l = document.createElement("link"); l.rel = "icon"; l.type = "image/svg+xml"; document.head.appendChild(l); links = [l]; }
      for (var i = 0; i < links.length; i++) if (links[i].getAttribute("href") !== href) { links[i].type = "image/svg+xml"; links[i].setAttribute("href", href); }
      var at = document.querySelectorAll('link[rel="apple-touch-icon"], link[rel="apple-touch-icon-precomposed"]');
      for (var k = 0; k < at.length; k++) if (/^data:/.test(at[k].getAttribute("href") || "")) at[k].setAttribute("href", "/apple-touch-icon.png?v=51.4");
      lastFav = href;
    } catch (e) {}
  }

  /* ---------- top-bar : verre au défilement ---------- */
  function onScroll() {
    document.documentElement.classList.toggle("tl-stuck", (window.scrollY || document.documentElement.scrollTop) > 10);
  }

  /* ---------- pages ---------- */
  var ROUTES = {
    sevrage: { ico: "leaf", t: ["Sevrage et objectifs", "Quitting & goals"], d: ["Arrêter, faire une pause ou réduire, à ton rythme.", "Stop, pause or cut down, at your pace."] },
    traitements: { ico: "pill", t: ["Traitements", "Medications"], d: ["Tes médicaments, tes horaires et tes rappels.", "Your meds, schedules and reminders."] },
    takoday: { ico: "sun", t: ["TakoDay", "TakoDay"], d: ["Ton résumé : hier, 7 jours, mois, année.", "Your recap: yesterday, week, month, year."] },
    tolerance: { ico: "gauge", t: ["Tolérance", "Tolerance"], d: ["Où en est ta tolérance, substance par substance.", "Where your tolerance stands, per substance."] },
    rapport: { ico: "doc", t: ["Rapport médecin", "Doctor report"], d: ["Un résumé clair à imprimer ou à montrer.", "A clear summary to print or show."] }
  };
  function currentRoute() {
    var m = /^#\/([a-z]+)\/?$/.exec(location.hash || "");
    return m && ROUTES[m[1]] ? m[1] : null;
  }
  function head(route) {
    var r = ROUTES[route];
    return '<div class="tl-head"><span class="tl-kicker">' + icon(r.ico) + " " + L("Comme dans l’app", "Just like the app") + "</span>" +
      "<h1>" + esc(L(r.t[0], r.t[1])) + '</h1><p class="tl-lead">' + esc(L(r.d[0], r.d[1])) + "</p></div>";
  }
  function localNote() {
    return '<p class="tl-small" style="text-align:center;margin-top:18px">' +
      esc(L("Ces données restent sur cet appareil (et dans ta synchronisation si tu es connecté·e). Rien n’est envoyé ailleurs.",
            "This data stays on this device (and in your sync if you are signed in). Nothing is sent anywhere else.")) +
      ' · <a class="tl-back" href="/app/">' + esc(L("Avoir l’app", "Get the app")) + "</a></p>";
  }
  function datalist(id) {
    var n = substanceNames(), h = '<datalist id="' + id + '">';
    for (var i = 0; i < n.length; i++) h += '<option value="' + esc(n[i]) + '">';
    return h + "</datalist>";
  }

  /* ===== Sevrage ===== */
  var SEV = "takologs-sevrage";
  function sevData() { var d = load(SEV, null) || {}; return { goals: d.goals || [], entries: d.entries || [] }; }
  function kindLabel(k) { return k === "reduce" ? L("Réduire", "Cut down") : k === "pause" ? L("Pause", "Break") : L("Arrêt", "Stop"); }
  function sevStreak(g, entries, ing) {
    var start = new Date(g.start), last = start;
    for (var i = 0; i < ing.length; i++) if (ing[i].name.toLowerCase() === g.substance.toLowerCase() && ing[i].time >= start && ing[i].time > last) last = ing[i].time;
    for (var k = 0; k < entries.length; k++) { var e = entries[k]; if (e.goalId === g.id && e.used && new Date(e.date) > last) last = new Date(e.date); }
    return Math.max(0, daysBetween(last, new Date()));
  }
  function sevUsedWeek(g, entries, ing) {
    var from = dayStart(new Date(Date.now() - 6 * 86400000)), days = {};
    for (var i = 0; i < ing.length; i++) if (ing[i].name.toLowerCase() === g.substance.toLowerCase() && ing[i].time >= from) days[ymd(ing[i].time)] = 1;
    for (var k = 0; k < entries.length; k++) { var e = entries[k]; if (e.goalId === g.id && e.used && new Date(e.date) >= from) days[ymd(e.date)] = 1; }
    return Object.keys(days).length;
  }
  function spark(list) {
    if (list.length < 2) return "";
    var w = 300, h = 90, n = list.length, pts = [], dots = "";
    for (var i = 0; i < n; i++) {
      var x = 8 + (w - 16) * i / (n - 1), y = 8 + (h - 16) * (1 - (Number(list[i].craving) || 0) / 10);
      pts.push(x.toFixed(1) + "," + y.toFixed(1));
      dots += '<circle cx="' + x.toFixed(1) + '" cy="' + y.toFixed(1) + '" r="4" fill="' + (list[i].used ? "var(--tl-danger)" : "var(--tl-warn)") + '"/>';
    }
    return '<svg class="tl-spark" viewBox="0 0 ' + w + " " + h + '" preserveAspectRatio="none" aria-hidden="true"><polyline points="' + pts.join(" ") +
      '" fill="none" stroke="var(--tl-warn)" stroke-width="2.5" stroke-linejoin="round" stroke-linecap="round"/>' + dots + "</svg>" +
      '<p class="tl-small">' + esc(L("Envie (0–10) · point rouge = jour de consommation", "Craving (0–10) · red dot = day of use")) + "</p>";
  }
  function renderSevrage(root) {
    var d = sevData(), ing = allIngestions(), h = head("sevrage");
    h += '<div class="tl-banner tl-caution"><div class="tl-bico">!</div><div><b>' + esc(L("Certains sevrages demandent un médecin", "Some withdrawals need a doctor")) + "</b>" +
      esc(L("Arrêter brutalement l’alcool, les benzodiazépines, le GHB/GBL ou les opioïdes après un usage régulier peut être dangereux (convulsions, malaises). Parles-en à un médecin ou à un CSAPA avant.",
            "Stopping alcohol, benzodiazepines, GHB/GBL or opioids abruptly after regular use can be dangerous (seizures, collapse). Talk to a doctor or an addiction service first.")) + "</div></div>";
    h += '<div class="tl-card" style="padding:0;margin-top:14px"><button class="tl-btn tl-primary tl-block" data-act="sev-new">+ ' + esc(L("Nouvel objectif", "New goal")) + "</button></div>";
    h += '<form class="tl-glass tl-card tl-form" data-form="sev-goal" hidden><h2>' + esc(L("Objectif", "Goal")) + "</h2>" +
      "<label>" + esc(L("Substance", "Substance")) + '</label><input type="text" name="substance" list="tl42-subs" required maxlength="60" autocomplete="off">' + datalist("tl42-subs") +
      "<label>" + esc(L("Ce que tu veux faire", "What you want to do")) + '</label><select name="kind"><option value="stop">' + esc(kindLabel("stop")) + '</option><option value="pause">' + esc(kindLabel("pause")) + '</option><option value="reduce">' + esc(kindLabel("reduce")) + "</option></select>" +
      '<div class="tl-grid2"><div><label>' + esc(L("Objectif en jours (0 = sans échéance)", "Goal in days (0 = open-ended)")) + '</label><input type="number" name="targetDays" min="0" max="3650" value="30"></div>' +
      "<div><label>" + esc(L("Réduire : jours max par semaine", "Cut down: max days per week")) + '</label><input type="number" name="maxDays" min="0" max="7" value="2"></div></div>' +
      "<label>" + esc(L("Pourquoi (pour toi)", "Why (for you)")) + '</label><input type="text" name="why" maxlength="160">' +
      '<input type="hidden" name="id"><div class="tl-row" style="margin-top:14px"><button class="tl-btn tl-primary" type="submit">' + esc(L("Enregistrer", "Save")) + '</button><button class="tl-btn" type="button" data-act="cancel">' + esc(L("Annuler", "Cancel")) + "</button></div></form>";
    if (!d.goals.length) {
      h += '<div class="tl-glass tl-card tl-empty"><div class="tl-ei">🏁</div><h3>' + esc(L("Aucun objectif pour l’instant", "No goal yet")) + '</h3><p class="tl-muted">' +
        esc(L("Choisis une substance et ce que tu veux changer. Tu pourras noter chaque jour tes envies et ton humeur.", "Pick a substance and what you want to change. You can log cravings and mood each day.")) + "</p></div>";
    }
    for (var i = 0; i < d.goals.length; i++) {
      var g = d.goals[i], list = d.entries.filter(function (e) { return e.goalId === g.id; }).sort(function (a, b) { return new Date(a.date) - new Date(b.date); });
      h += '<div class="tl-glass tl-card"><div class="tl-between"><div class="tl-row"><h2 style="margin:0">' + esc(g.substance) + '</h2><span class="tl-chip">' + esc(kindLabel(g.kind)) + "</span></div>" +
        '<button class="tl-btn tl-sm" data-act="sev-edit" data-id="' + esc(g.id) + '">' + esc(L("Modifier", "Edit")) + "</button></div>";
      if (g.kind === "reduce") {
        var used = sevUsedWeek(g, d.entries, ing);
        h += '<p style="margin-top:10px;font-weight:700;color:' + (used <= g.maxDays ? "var(--tl-good)" : "var(--tl-warn)") + '">' +
          esc(L(used + " jour(s) de consommation sur 7 · objectif ≤ " + g.maxDays, used + " day(s) of use out of 7 · goal ≤ " + g.maxDays)) + "</p>";
      } else {
        var st = sevStreak(g, d.entries, ing);
        h += '<div class="tl-row" style="margin-top:10px;align-items:baseline"><span class="tl-big">' + st + "</span><span>" + esc(L("jour(s) sans", "day(s) without")) + "</span></div>";
        if (g.targetDays > 0) h += '<div class="tl-bar" style="margin-top:10px"><i style="width:' + Math.min(100, Math.round(st / g.targetDays * 100)) + '%"></i></div><p class="tl-small" style="margin-top:4px">' + esc(L("Objectif : " + g.targetDays + " jours", "Goal: " + g.targetDays + " days")) + "</p>";
      }
      if (g.why) h += '<p class="tl-muted" style="font-style:italic">« ' + esc(g.why) + " »</p>";
      h += spark(list.slice(-30));
      if (list.length) h += '<p class="tl-small">' + esc(L("Dernière note : ", "Last entry: ")) + esc(fmtDate(list[list.length - 1].date)) + "</p>";
      h += '<form class="tl-form" data-form="sev-day" data-id="' + esc(g.id) + '" hidden><label>' + esc(L("Envie (0 à 10)", "Craving (0 to 10)")) + ' <output>3</output></label><input type="range" name="craving" min="0" max="10" value="3">' +
        "<label>" + esc(L("Humeur (1 à 5)", "Mood (1 to 5)")) + ' <output>3</output></label><input type="range" name="mood" min="1" max="5" value="3">' +
        '<label class="tl-check"><input type="checkbox" name="used"> ' + esc(L("J’ai consommé aujourd’hui", "I used today")) + "</label>" +
        "<label>" + esc(L("Note", "Note")) + '</label><textarea name="note" rows="2" maxlength="500"></textarea>' +
        '<div class="tl-row" style="margin-top:12px"><button class="tl-btn tl-primary" type="submit">' + esc(L("Enregistrer", "Save")) + '</button><button class="tl-btn" type="button" data-act="cancel">' + esc(L("Annuler", "Cancel")) + "</button></div></form>" +
        '<button class="tl-btn tl-block" style="margin-top:12px" data-act="sev-log" data-id="' + esc(g.id) + '">' + esc(L("Noter ma journée", "Log my day")) + "</button></div>";
    }
    h += '<div class="tl-glass tl-card"><h2>' + esc(L("Parler à quelqu’un", "Talk to someone")) + '</h2><p class="tl-small">' + esc(L("France, anonyme et gratuit, 7j/7 de 8 h à 2 h", "France, anonymous and free, daily 8am–2am")) + "</p>" +
      tel("Drogues Info Service", "0800231313", "0 800 23 13 13") + tel("Alcool Info Service", "0980980930", "0 980 980 930") +
      tel("Écoute Cannabis", "0980980940", "0 980 980 940") + tel("Tabac Info Service", "3989", "39 89") +
      '<p style="margin-top:10px;font-weight:700;color:var(--tl-danger)">' + esc(L("En cas d’urgence : 15 (SAMU) ou 112.", "Emergency: 15 (SAMU) or 112.")) + "</p></div>";
    root.innerHTML = h + localNote();
  }
  function tel(name, num, disp) { return '<a class="tl-tel" href="tel:' + num + '">' + esc(name) + "<span>" + esc(disp) + "</span></a>"; }

  /* ===== Traitements ===== */
  var MEDS = "takologs-meds";
  function medData() { var d = load(MEDS, null) || {}; return { meds: d.meds || [], log: d.log || [] }; }
  function medTakenToday(m, log, time) {
    var today = ymd(new Date());
    return log.some(function (x) { return x.medId === m.id && ymd(x.at) === today && (x.slot || "") === (time || ""); });
  }
  function renderTraitements(root) {
    var d = medData(), h = head("traitements"), now = new Date(), hm = String(now.getHours()).padStart(2, "0") + ":" + String(now.getMinutes()).padStart(2, "0");
    h += '<div class="tl-banner tl-caution"><div class="tl-bico">!</div><div><b>' + esc(L("Interactions", "Interactions")) + "</b>" +
      esc(L("Certains traitements (antidépresseurs, benzodiazépines, opioïdes, antirétroviraux…) interagissent fortement avec les drogues. Vérifie chaque fiche substance et parles-en à ton médecin ou ton pharmacien.",
            "Some medications (antidepressants, benzodiazepines, opioids, antiretrovirals…) interact strongly with drugs. Check each substance page and talk to your doctor or pharmacist.")) + "</div></div>";
    var sched = [];
    d.meds.forEach(function (m) { (m.times && m.times.length ? m.times : [""]).forEach(function (t) { sched.push({ m: m, t: t }); }); });
    sched.sort(function (a, b) { return (a.t || "99").localeCompare(b.t || "99"); });
    h += '<div class="tl-glass tl-card"><div class="tl-between"><h2 style="margin:0">' + esc(L("Aujourd’hui", "Today")) + "</h2>" +
      (("Notification" in window) && Notification.permission !== "granted" && d.meds.length ? '<button class="tl-btn tl-sm" data-act="med-notify">' + esc(L("Activer les rappels", "Turn on reminders")) + "</button>" : "") + "</div>";
    if (!sched.length) h += '<div class="tl-empty"><div class="tl-ei">💊</div><p>' + esc(L("Ajoute un traitement pour voir ton planning du jour.", "Add a medication to see today’s schedule.")) + "</p></div>";
    else {
      h += '<ul class="tl-list">';
      sched.forEach(function (s) {
        var done = medTakenToday(s.m, d.log, s.t), late = !done && s.t && s.t < hm;
        h += '<li class="tl-between"><div><b>' + esc(s.t || L("À la demande", "As needed")) + "</b> · " + esc(s.m.name) + (s.m.dose ? ' <span class="tl-muted">' + esc(s.m.dose) + "</span>" : "") +
          (done ? ' · <span class="tl-dose-done">' + esc(L("pris", "taken")) + "</span>" : late ? ' · <span class="tl-dose-late">' + esc(L("en retard", "late")) + "</span>" : "") + "</div>" +
          (done ? "" : '<button class="tl-btn tl-sm tl-primary" data-act="med-take" data-id="' + esc(s.m.id) + '" data-slot="' + esc(s.t) + '">' + esc(L("Pris", "Taken")) + "</button>") + "</li>";
      });
      h += "</ul>";
    }
    h += "</div>";
    h += '<div class="tl-card" style="padding:0"><button class="tl-btn tl-primary tl-block" data-act="med-new">+ ' + esc(L("Ajouter un traitement", "Add a medication")) + "</button></div>";
    h += '<form class="tl-glass tl-card tl-form" data-form="med" hidden><h2>' + esc(L("Traitement", "Medication")) + "</h2>" +
      "<label>" + esc(L("Nom", "Name")) + '</label><input type="text" name="name" required maxlength="60">' +
      "<label>" + esc(L("Dose (ex. 20 mg)", "Dose (e.g. 20 mg)")) + '</label><input type="text" name="dose" maxlength="40">' +
      "<label>" + esc(L("Horaires (séparés par des virgules, ex. 08:00, 20:00 — vide = à la demande)", "Times (comma separated, e.g. 08:00, 20:00 — empty = as needed)")) + '</label><input type="text" name="times" maxlength="80" placeholder="08:00, 20:00">' +
      "<label>" + esc(L("Note", "Note")) + '</label><input type="text" name="note" maxlength="160">' +
      '<input type="hidden" name="id"><div class="tl-row" style="margin-top:14px"><button class="tl-btn tl-primary" type="submit">' + esc(L("Enregistrer", "Save")) + '</button><button class="tl-btn" type="button" data-act="cancel">' + esc(L("Annuler", "Cancel")) + '</button><button class="tl-btn tl-danger" type="button" data-act="med-del" hidden>' + esc(L("Supprimer", "Delete")) + "</button></div></form>";
    if (d.meds.length) {
      h += '<div class="tl-glass tl-card"><h2>' + esc(L("Mes traitements", "My medications")) + '</h2><ul class="tl-list">';
      d.meds.forEach(function (m) {
        h += '<li class="tl-between"><div><b>' + esc(m.name) + "</b>" + (m.dose ? " · " + esc(m.dose) : "") + '<div class="tl-small">' + esc((m.times || []).join(" · ") || L("À la demande", "As needed")) + (m.note ? " · " + esc(m.note) : "") + "</div></div>" +
          '<button class="tl-btn tl-sm" data-act="med-edit" data-id="' + esc(m.id) + '">' + esc(L("Modifier", "Edit")) + "</button></li>";
      });
      h += "</ul></div>";
    }
    var hist = d.log.slice(-15).reverse();
    if (hist.length) {
      h += '<div class="tl-glass tl-card"><h2>' + esc(L("Historique", "History")) + '</h2><ul class="tl-list">';
      hist.forEach(function (x) { var m = d.meds.filter(function (y) { return y.id === x.medId; })[0]; h += "<li>" + esc(m ? m.name : "?") + ' <span class="tl-small">· ' + esc(fmtDate(x.at, true)) + "</span></li>"; });
      h += "</ul></div>";
    }
    root.innerHTML = h + localNote();
  }
  var notified = {};
  function medTick() {
    try {
      if (!("Notification" in window) || Notification.permission !== "granted") return;
      var d = medData(), now = new Date(), hm = String(now.getHours()).padStart(2, "0") + ":" + String(now.getMinutes()).padStart(2, "0");
      d.meds.forEach(function (m) {
        (m.times || []).forEach(function (t) {
          var k = m.id + "|" + t + "|" + ymd(now);
          if (t === hm && !notified[k] && !medTakenToday(m, d.log, t)) {
            notified[k] = 1;
            new Notification("TakoLogs · " + L("Traitement", "Medication"), { body: m.name + (m.dose ? " " + m.dose : "") + " · " + t, icon: "/icon-192.png" });
          }
        });
      });
    } catch (e) {}
  }

  /* ===== TakoDay ===== */
  var tdPeriod = "7";
  function renderTakoDay(root) {
    var ing = allIngestions(), now = new Date(), from, to = now, label;
    if (tdPeriod === "1") { from = dayStart(new Date(now - 86400000)); to = dayStart(now); label = L("Hier", "Yesterday"); }
    else { from = dayStart(new Date(now - (Number(tdPeriod) - 1) * 86400000)); label = tdPeriod === "7" ? L("7 derniers jours", "Last 7 days") : tdPeriod === "30" ? L("30 derniers jours", "Last 30 days") : L("12 derniers mois", "Last 12 months"); }
    var sel = ing.filter(function (x) { return x.time >= from && x.time < (tdPeriod === "1" ? to : new Date(+now + 1)); });
    var days = {}, subs = {}, sessions = {}, wd = [0, 0, 0, 0, 0, 0, 0];
    sel.forEach(function (x) { days[ymd(x.time)] = 1; sessions[x.exp] = 1; var k = x.name; subs[k] = (subs[k] || 0) + 1; wd[x.time.getDay()]++; });
    var nDays = Object.keys(days).length, nSubs = Object.keys(subs).length, nSess = Object.keys(sessions).length;
    var span = Math.max(1, daysBetween(from, tdPeriod === "1" ? from : now) + 1);
    var top = Object.keys(subs).sort(function (a, b) { return subs[b] - subs[a]; }).slice(0, 5);
    var wdNames = lang() === "fr" ? ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"] : ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
    var busiest = sel.length ? wdNames[wd.indexOf(Math.max.apply(null, wd))] : "–";
    var h = head("takoday");
    h += '<div style="text-align:center;margin-top:12px"><div class="tl-glass tl-tabs" role="tablist">';
    [["1", L("Hier", "Yesterday")], ["7", L("7 jours", "7 days")], ["30", L("Mois", "Month")], ["365", L("Année", "Year")]].forEach(function (p) {
      h += '<button class="tl-tab" role="tab" data-act="td" data-p="' + p[0] + '" aria-selected="' + (p[0] === tdPeriod) + '">' + esc(p[1]) + "</button>";
    });
    h += "</div></div>";
    h += '<div class="tl-story" style="margin-top:16px" id="tl42-story"><p class="tl-kicker" style="color:#fff;opacity:.85">TakoDay · ' + esc(label) + "</p>";
    if (!sel.length) {
      h += '<div class="tl-sbig" style="margin-top:20px">0</div><h2 style="margin-top:8px">' + esc(L("Aucune prise sur cette période", "No dose in this period")) + '</h2><p style="opacity:.85">' +
        esc(L("Une pause, c’est aussi une info utile. Ta tolérance redescend.", "A break is useful info too. Your tolerance is going down.")) + "</p>";
    } else {
      h += '<div class="tl-sbig" style="margin-top:14px">' + nDays + '<span style="font-size:22px;opacity:.85"> / ' + span + "</span></div>" +
        '<h2 style="margin-top:6px">' + esc(L("jour(s) avec au moins une prise", "day(s) with at least one dose")) + "</h2>" +
        '<div class="tl-sgrid"><div><b>' + sel.length + "</b><span>" + esc(L("prises", "doses")) + "</span></div><div><b>" + nSess + "</b><span>" + esc(L("sessions", "sessions")) + "</span></div>" +
        "<div><b>" + nSubs + "</b><span>" + esc(L("substances", "substances")) + "</span></div><div><b>" + esc(span - nDays) + "</b><span>" + esc(L("jours sans", "days without")) + "</span></div></div>" +
        '<p style="margin-top:14px;opacity:.9">' + esc(L("Jour le plus chargé : ", "Busiest day: ")) + "<b>" + esc(busiest) + "</b></p>";
    }
    h += '<div class="tl-sfoot"><svg viewBox="0 0 1024 1024" width="26" height="26" class="tl-icon">' + markInner() + "</svg>TakoLogs</div></div>";
    if (top.length) {
      var max = subs[top[0]];
      h += '<div class="tl-glass tl-card"><h2>' + esc(L("Substances les plus notées", "Most logged substances")) + "</h2>";
      top.forEach(function (k) { h += '<div style="margin-top:10px"><div class="tl-between"><b>' + esc(k) + '</b><span class="tl-small">' + esc(plural(subs[k], "prise", "prises", "dose", "doses")) + '</span></div><div class="tl-bar" style="margin-top:4px"><i style="width:' + Math.round(subs[k] / max * 100) + '%"></i></div></div>'; });
      h += "</div>";
    }
    h += '<div class="tl-row tl-noprint" style="justify-content:center;margin-top:14px"><button class="tl-btn tl-primary" data-act="td-share">' + esc(L("Partager mon résumé", "Share my recap")) + "</button></div>";
    root.innerHTML = h + localNote();
  }

  /* ===== Tolérance ===== */
  function renderTolerance(root) {
    var j = journal(), ing = allIngestions(), last = {}, h = head("tolerance");
    ing.forEach(function (x) { var k = x.name.toLowerCase(); if (!last[k] || x.time > last[k].time) last[k] = x; });
    var reset = {}; j.tolerance.forEach(function (t) { if (t && t.substanceName) reset[String(t.substanceName).toLowerCase()] = Number(t.resetDays) || 14; });
    var rows = Object.keys(last).map(function (k) {
      var since = Math.max(0, daysBetween(last[k].time, new Date())), r = reset[k] || 14;
      return { name: last[k].name, since: since, reset: r, pct: Math.min(100, Math.round(since / r * 100)), date: last[k].time };
    }).sort(function (a, b) { return a.pct - b.pct; });
    h += '<div class="tl-banner tl-caution"><div class="tl-bico">i</div><div>' + esc(L("Estimation simple : la tolérance redescend avec le temps depuis la dernière prise (14 jours par défaut, réglable dans les Logs). Les tolérances croisées existent (ex. LSD ↔ psilocybine, MDMA ↔ amphétamines) : la plus haute s’applique.",
      "Simple estimate: tolerance goes down with time since the last dose (14 days by default, adjustable in Logs). Cross-tolerance exists (e.g. LSD ↔ psilocybin, MDMA ↔ amphetamines): the highest applies.")) + "</div></div>";
    if (!rows.length) h += '<div class="tl-glass tl-card tl-empty"><div class="tl-ei">📉</div><p>' + esc(L("Rien dans ton journal pour l’instant. Ajoute une prise depuis Logs pour suivre ta tolérance.", "Nothing in your journal yet. Add a dose from Logs to follow your tolerance.")) + '</p><a class="tl-btn tl-primary" href="/#/logs">' + esc(L("Ouvrir les logs", "Open logs")) + "</a></div>";
    rows.forEach(function (r) {
      var c = 2 * Math.PI * 26, status = r.pct >= 100 ? L("Revenue à la normale", "Back to baseline") : r.pct >= 50 ? L("Partielle", "Partial") : L("Élevée", "High");
      h += '<div class="tl-glass tl-card tl-row" style="flex-wrap:nowrap"><svg class="tl-ring" viewBox="0 0 64 64" aria-hidden="true"><circle class="tl-ring-bg" cx="32" cy="32" r="26"/><circle class="tl-ring-fg" cx="32" cy="32" r="26" stroke-dasharray="' + (c * r.pct / 100).toFixed(1) + " " + c.toFixed(1) + '"/><text x="32" y="32">' + r.pct + "%</text></svg>" +
        '<div style="min-width:0"><h3>' + esc(r.name) + '</h3><p class="tl-muted" style="margin:2px 0 0">' + esc(status) + " · " + esc(L("dernière prise il y a ", "last dose ")) + esc(plural(r.since, "jour", "jours", "day", "days")) + esc(L("", " ago")) +
        '</p><p class="tl-small" style="margin:0">' + esc(L("Retour estimé après " + r.reset + " jours", "Estimated reset after " + r.reset + " days")) + "</p></div></div>";
    });
    root.innerHTML = h + localNote();
  }

  /* ===== Rapport médecin ===== */
  var rpPeriod = "90";
  function renderRapport(root) {
    var ing = allIngestions(), from = dayStart(new Date(Date.now() - (Number(rpPeriod) - 1) * 86400000)), sel = ing.filter(function (x) { return x.time >= from; });
    var by = {};
    sel.forEach(function (x) {
      var k = x.name.toLowerCase(), b = by[k] || (by[k] = { name: x.name, days: {}, n: 0, totals: {}, routes: {}, last: x.time });
      b.days[ymd(x.time)] = 1; b.n++; if (x.time > b.last) b.last = x.time; if (x.route) b.routes[x.route] = 1;
      var dose = parseFloat(String(x.dose).replace(",", ".")); if (isFinite(dose)) b.totals[x.unit || ""] = (b.totals[x.unit || ""] || 0) + dose;
    });
    var meds = medData().meds, sev = sevData().goals, h = head("rapport");
    h += '<div style="text-align:center;margin-top:12px" class="tl-noprint"><div class="tl-glass tl-tabs" role="tablist">';
    [["30", L("30 jours", "30 days")], ["90", L("3 mois", "3 months")], ["365", L("12 mois", "12 months")]].forEach(function (p) {
      h += '<button class="tl-tab" role="tab" data-act="rp" data-p="' + p[0] + '" aria-selected="' + (p[0] === rpPeriod) + '">' + esc(p[1]) + "</button>";
    });
    h += '</div></div><div class="tl-glass tl-card"><div class="tl-between"><div><h2 style="margin:0">' + esc(L("Résumé de consommation", "Use summary")) + '</h2><p class="tl-small" style="margin:0">' + esc(fmtDate(from)) + " → " + esc(fmtDate(new Date())) + "</p></div>" +
      '<button class="tl-btn tl-primary tl-noprint" data-act="rp-print">' + esc(L("Imprimer / PDF", "Print / PDF")) + "</button></div>";
    var keys = Object.keys(by).sort(function (a, b) { return Object.keys(by[b].days).length - Object.keys(by[a].days).length; });
    if (!keys.length) h += '<p class="tl-muted" style="margin-top:12px">' + esc(L("Aucune prise notée sur cette période.", "No dose logged in this period.")) + "</p>";
    else {
      h += '<div style="overflow-x:auto;margin-top:10px"><table><thead><tr><th>' + esc(L("Substance", "Substance")) + "</th><th>" + esc(L("Jours", "Days")) + "</th><th>" + esc(L("Prises", "Doses")) + "</th><th>" + esc(L("Total", "Total")) + "</th><th>" + esc(L("Voie", "Route")) + "</th><th>" + esc(L("Dernière", "Last")) + "</th></tr></thead><tbody>";
      keys.forEach(function (k) {
        var b = by[k], tot = Object.keys(b.totals).map(function (u) { return (Math.round(b.totals[u] * 100) / 100) + " " + u; }).join(", ");
        h += "<tr><td><b>" + esc(b.name) + "</b></td><td>" + Object.keys(b.days).length + "</td><td>" + b.n + "</td><td>" + esc(tot || "–") + "</td><td>" + esc(Object.keys(b.routes).join(", ") || "–") + "</td><td>" + esc(fmtDate(b.last)) + "</td></tr>";
      });
      h += "</tbody></table></div>";
    }
    h += "</div>";
    h += '<div class="tl-glass tl-card"><h2>' + esc(L("Traitements en cours", "Current medications")) + "</h2>" + (meds.length ? '<ul class="tl-list">' + meds.map(function (m) { return "<li><b>" + esc(m.name) + "</b>" + (m.dose ? " · " + esc(m.dose) : "") + ' <span class="tl-small">' + esc((m.times || []).join(", ")) + "</span></li>"; }).join("") + "</ul>" : '<p class="tl-muted">' + esc(L("Aucun traitement noté.", "No medication logged.")) + "</p>") + "</div>";
    h += '<div class="tl-glass tl-card"><h2>' + esc(L("Objectifs", "Goals")) + "</h2>" + (sev.length ? '<ul class="tl-list">' + sev.map(function (g) { return "<li><b>" + esc(g.substance) + "</b> · " + esc(kindLabel(g.kind)) + ' <span class="tl-small">' + esc(L("depuis le ", "since ")) + esc(fmtDate(g.start)) + "</span></li>"; }).join("") + "</ul>" : '<p class="tl-muted">' + esc(L("Aucun objectif de sevrage.", "No quitting goal.")) + "</p>") + "</div>";
    h += '<p class="tl-small" style="margin-top:14px">' + esc(L("Document généré par TakoLogs à partir du journal personnel. Les quantités sont déclaratives et non vérifiées.", "Generated by TakoLogs from a personal journal. Amounts are self-reported and unverified.")) + "</p>";
    root.innerHTML = h;
  }

  var RENDER = { sevrage: renderSevrage, traitements: renderTraitements, takoday: renderTakoDay, tolerance: renderTolerance, rapport: renderRapport };

  /* ---------- actions ---------- */
  function rerender() { var r = currentRoute(), el = document.getElementById("tl42-page"); if (r && el) RENDER[r](el); }
  function showForm(root, name, data) {
    var f = root.querySelector('[data-form="' + name + '"]' + (data && data.__scope ? '[data-id="' + data.__scope + '"]' : ""));
    if (!f) return null;
    f.hidden = false;
    if (data) for (var k in data) { if (k === "__scope") continue; var inp = f.elements[k]; if (inp) inp.value = data[k] == null ? "" : data[k]; }
    var first = f.querySelector("input:not([type=hidden]),select,textarea"); if (first) try { first.focus(); } catch (e) {}
    return f;
  }
  function onClick(ev) {
    var root = document.getElementById("tl42-page"); if (!root) return;
    var b = ev.target.closest && ev.target.closest("[data-act]"); if (!b || !root.contains(b)) return;
    var act = b.getAttribute("data-act"), id = b.getAttribute("data-id");
    if (act === "cancel") { var f = b.closest("form"); if (f) f.hidden = true; return; }
    if (act === "sev-new") { var nf = showForm(root, "sev-goal"); if (nf) nf.reset(); return; }
    if (act === "sev-edit") {
      var g = sevData().goals.filter(function (x) { return x.id === id; })[0];
      if (g) { var ef = showForm(root, "sev-goal", { substance: g.substance, kind: g.kind, targetDays: g.targetDays, maxDays: g.maxDays, why: g.why, id: g.id }); if (ef) ef.scrollIntoView({ behavior: "smooth", block: "center" }); }
      return;
    }
    if (act === "sev-log") { b.hidden = true; showForm(root, "sev-day", { __scope: id }); return; }
    if (act === "med-new") { var mf = showForm(root, "med"); if (mf) { mf.reset(); mf.querySelector('[data-act="med-del"]').hidden = true; } return; }
    if (act === "med-edit") {
      var m = medData().meds.filter(function (x) { return x.id === id; })[0];
      if (m) { var f2 = showForm(root, "med", { name: m.name, dose: m.dose, times: (m.times || []).join(", "), note: m.note, id: m.id }); if (f2) { f2.querySelector('[data-act="med-del"]').hidden = false; f2.scrollIntoView({ behavior: "smooth", block: "center" }); } }
      return;
    }
    if (act === "med-del") {
      var f3 = b.closest("form"), mid = f3 && f3.elements.id.value; if (!mid) return;
      var d = medData(); d.meds = d.meds.filter(function (x) { return x.id !== mid; }); save(MEDS, d); rerender(); return;
    }
    if (act === "med-take") { var d2 = medData(); d2.log.push({ medId: id, slot: b.getAttribute("data-slot") || "", at: new Date().toISOString() }); d2.log = d2.log.slice(-500); save(MEDS, d2); rerender(); return; }
    if (act === "med-notify") { try { Notification.requestPermission().then(function () { rerender(); }); } catch (e) {} return; }
    if (act === "td") { tdPeriod = b.getAttribute("data-p"); rerender(); return; }
    if (act === "rp") { rpPeriod = b.getAttribute("data-p"); rerender(); return; }
    if (act === "rp-print") { window.print(); return; }
    if (act === "td-share") {
      var st = document.getElementById("tl42-story"), txt = st ? st.innerText.replace(/\n+/g, " · ") : "TakoDay";
      if (navigator.share) navigator.share({ title: "TakoDay", text: txt }).catch(function () {});
      else if (navigator.clipboard) navigator.clipboard.writeText(txt).then(function () { b.textContent = L("Copié !", "Copied!"); }).catch(function () {});
      return;
    }
  }
  function onSubmit(ev) {
    var root = document.getElementById("tl42-page"); if (!root || !root.contains(ev.target)) return;
    var f = ev.target, name = f.getAttribute("data-form"); if (!name) return;
    ev.preventDefault();
    var E = f.elements;
    if (name === "sev-goal") {
      var d = sevData(), id = E.id.value || uid(), sub = String(E.substance.value || "").trim(); if (!sub) return;
      var prev = d.goals.filter(function (x) { return x.id === id; })[0];
      var g = { id: id, substance: sub, kind: E.kind.value, targetDays: Math.max(0, parseInt(E.targetDays.value, 10) || 0), maxDays: Math.max(0, Math.min(7, parseInt(E.maxDays.value, 10) || 0)), why: String(E.why.value || "").trim(), start: prev ? prev.start : new Date().toISOString(), active: true };
      d.goals = prev ? d.goals.map(function (x) { return x.id === id ? g : x; }) : d.goals.concat([g]);
      save(SEV, d); rerender(); return;
    }
    if (name === "sev-day") {
      var d2 = sevData();
      d2.entries.push({ id: uid(), goalId: f.getAttribute("data-id"), date: new Date().toISOString(), craving: Number(E.craving.value) || 0, mood: Number(E.mood.value) || 3, used: !!E.used.checked, note: String(E.note.value || "").slice(0, 500) });
      d2.entries = d2.entries.slice(-2000);
      save(SEV, d2); rerender(); return;
    }
    if (name === "med") {
      var d3 = medData(), mid = E.id.value || uid(), nm = String(E.name.value || "").trim(); if (!nm) return;
      var times = String(E.times.value || "").split(/[,;\s]+/).map(function (t) { var m = /^(\d{1,2})[:hH](\d{2})?$/.exec(t.trim()); return m ? String(Math.min(23, +m[1])).padStart(2, "0") + ":" + String(Math.min(59, +(m[2] || 0))).padStart(2, "0") : null; }).filter(Boolean).sort();
      var med = { id: mid, name: nm, dose: String(E.dose.value || "").trim(), times: times, note: String(E.note.value || "").trim() };
      var had = d3.meds.some(function (x) { return x.id === mid; });
      d3.meds = had ? d3.meds.map(function (x) { return x.id === mid ? med : x; }) : d3.meds.concat([med]);
      save(MEDS, d3); rerender(); return;
    }
  }
  function onInput(ev) {
    var t = ev.target; if (!t || t.type !== "range") return;
    var lab = t.previousElementSibling; var o = lab && lab.querySelector("output"); if (o) o.textContent = t.value;
  }

  /* ---------- montage des pages dans <main> ---------- */
  var mounted = null, baseTitle = null;
  function mount() {
    var route = currentRoute(), main = document.querySelector("#root main") || document.querySelector("main");
    var page = document.getElementById("tl42-page");
    if (!route) {
      if (page) page.remove();
      if (baseTitle !== null && mounted) { try { if (/ · TakoLogs$/.test(document.title)) document.title = baseTitle; } catch (e) {} }
      var hid = document.querySelectorAll("[data-tl42-hidden]");
      for (var i = 0; i < hid.length; i++) hid[i].removeAttribute("data-tl42-hidden");
      mounted = null;
      return;
    }
    if (!main) return;
    var foot = null;
    for (var c = main.firstElementChild; c; c = c.nextElementSibling) {
      if (c.tagName === "FOOTER") { foot = foot || c; continue; }
      if (c.id !== "tl42-page" && !c.hasAttribute("data-tl42-hidden")) c.setAttribute("data-tl42-hidden", "1");
    }
    if (!page) {
      page = document.createElement("div");
      page.id = "tl42-page";
      page.className = "tl42";
      main.insertBefore(page, foot);
    } else if (page.parentNode !== main || (foot && page.nextElementSibling !== foot)) main.insertBefore(page, foot);
    if (mounted !== route) {
      mounted = route;
      RENDER[route](page);
      if (baseTitle === null) baseTitle = /· TakoLogs$/.test(document.title) ? "TakoLogs" : document.title;
      try { document.title = L(ROUTES[route].t[0], ROUTES[route].t[1]) + " · TakoLogs"; } catch (e) {}
      window.scrollTo(0, 0);
    }
  }

  /* ---------- bloc d'accueil « Les outils de l'app » ---------- */
  function isHome() { var h = location.hash; return location.pathname === "/" && (h === "" || h === "#" || h === "#/"); }
  function hub() {
    var ex = document.getElementById("tl42-hub");
    if (!isHome()) { if (ex) ex.remove(); return; }
    var anchor = document.getElementById("tl-app-banner");
    if (!anchor) {
      var main = document.querySelector("main"), h1 = main && main.querySelector("h1"); if (!h1) return;
      anchor = h1; while (anchor.parentElement && anchor.parentElement !== main && !/space-y/.test(String(anchor.parentElement.className))) anchor = anchor.parentElement;
      if (!anchor.parentElement) return;
    }
    if (ex && ex.previousElementSibling === anchor && ex.getAttribute("data-l") === lang()) return;
    if (ex) ex.remove();
    var el = document.createElement("section");
    el.id = "tl42-hub"; el.className = "tl42-hub tl-glass"; el.setAttribute("data-l", lang());
    var h = '<div class="tl-hub-head"><div><p class="tl-hub-k">' + esc(L("Nouveau sur le site", "New on the website")) + "</p><h2>" + esc(L("Les outils de l’app, ici aussi", "The app’s tools, here too")) +
      '</h2></div><a class="tl-hub-more" href="/app/">' + esc(L("Avoir l’app ", "Get the app ")) + APP_VERSION + " →</a></div><div class=\"tl-hub-grid\">";
    Object.keys(ROUTES).forEach(function (k) {
      var r = ROUTES[k];
      h += '<a class="tl-hub-item" href="/#/' + k + '"><span class="tl-hub-ico">' + icon(r.ico) + "</span><b>" + esc(L(r.t[0], r.t[1])) + '</b><span class="tl-hub-d">' + esc(L(r.d[0], r.d[1])) + "</span></a>";
    });
    el.innerHTML = h + "</div>";
    anchor.insertAdjacentElement("afterend", el);
  }

  /* ---------- liens dans le menu « Plus » (bureau) et le tiroir (mobile) ---------- */
  function menus() {
    var refs = document.querySelectorAll('a[href="/#/alerts"], a[href="#/alerts"]');
    for (var i = 0; i < refs.length; i++) {
      var a = refs[i];
      if (a.closest("footer") || a.closest("#tl42-hub") || /glass-strong|apple-card|card-hover/.test(a.className)) continue;
      var sec = a.parentElement; if (sec && /grid/.test(sec.className)) sec = sec.parentElement;
      if (!sec || !sec.parentElement || sec.parentElement.querySelector("[data-tl42-menu]")) continue;
      var clone = sec.cloneNode(true);
      clone.setAttribute("data-tl42-menu", "1");
      var links = clone.querySelectorAll("a"), holder = links.length ? links[0].parentElement : clone, tmpl = links[0];
      if (!tmpl) continue;
      for (var k = 0; k < links.length; k++) links[k].remove();
      var title = clone.querySelector("p,span,h3,h4,div:not(.grid)");
      if (title && !title.querySelector("a")) title.textContent = L("Suivi · comme dans l’app", "Tracking · like the app");
      Object.keys(ROUTES).concat(["app"]).forEach(function (key) {
        var n = tmpl.cloneNode(false);
        n.className = String(tmpl.className).replace(/\b(active|bg-clay-500|text-white|shadow-lg)\b/g, "");
        n.removeAttribute("aria-current"); n.removeAttribute("data-status");
        n.setAttribute("href", key === "app" ? "/app/" : "/#/" + key);
        n.innerHTML = key === "app" ? icon("phone", "tl-mi") + esc(L("L’app iPhone et Android", "iPhone & Android app")) : icon(ROUTES[key].ico, "tl-mi") + esc(L(ROUTES[key].t[0], ROUTES[key].t[1]));
        holder.appendChild(n);
      });
      sec.parentElement.insertBefore(clone, sec.nextSibling);
    }
  }

  /* ---------- carte « Mises à jour » de l'accueil (restait sur 37.3) ---------- */
  var NOTES = {
    fr: { nouv: ["Logo « Courbe » de l’app partout sur le site.", "Top-bar et dock en Liquid Glass, comme l’app et la page /app/.", "Nouvelles pages : Sevrage, Traitements, TakoDay, Tolérance, Rapport médecin.", "Bloc « Les outils de l’app » sur l’accueil."],
          corr: ["Barre du haut : reflet clair sous le logo et molécules qui débordaient.", "Barre TakoAI : trait lumineux décollé du champ.", "Carte Mises à jour bloquée sur la 37.3."] },
    en: { nouv: ["The app’s “Curve” logo across the site.", "Liquid Glass top bar and dock, like the app and the /app/ page.", "New pages: Quitting, Medications, TakoDay, Tolerance, Doctor report.", "“The app’s tools” block on the home page."],
          corr: ["Top bar: light streak under the logo and molecules spilling over.", "TakoAI bar: glow line detached from the field.", "Updates card stuck on 37.3."] }
  };
  /* Remplace le texte d'un élément sans retirer ses nœuds texte (React les garde en référence) */
  function setText(el, txt) {
    var first = true;
    for (var c = el.firstChild; c; c = c.nextSibling) {
      if (c.nodeType !== 3) continue;
      c.nodeValue = first ? txt : "";
      first = false;
    }
    if (first) el.appendChild(document.createTextNode(txt));
  }
  function changelogCard() {
    try {
      var main = document.querySelector("main"); if (!main) return;
      /* Numéros de version figés dans l'app web (v37.4.1) : on affiche celui du site */
      var leaves = main.querySelectorAll("p, span, b, small, div");
      for (var v = 0; v < leaves.length; v++) {
        var lf = leaves[v];
        if (lf.childElementCount || lf.closest("[data-tl-vers]")) continue;
        if (/^v3[0-9]\.[0-9.]+$/.test((lf.textContent || "").trim())) setText(lf, "v" + SITE_VERSION);
      }
      var kick = null, els = main.querySelectorAll("p, span, h2, h3, div");
      for (var i = 0; i < els.length; i++) {
        var el = els[i];
        if (el.querySelector("p, span, div, h2, h3, a, b")) continue;
        var t = (el.textContent || "").replace(/\s+/g, " ").trim();
        if (/^(mises? [aà] jour|updates?) ?·? ?takologs ?v?3[0-9.]+$/i.test(t)) { kick = el; break; }
      }
      if (!kick) return;
      var card = kick.closest(".glass-strong, a, section");
      if (!card || card === main || card.getAttribute("data-tl42-cl")) return;
      card.setAttribute("data-tl42-cl", "1");
      setText(kick, L("Mises à jour · TakoLogs ", "Updates · TakoLogs ") + SITE_VERSION);
      var w2 = document.createTreeWalker(card, NodeFilter.SHOW_TEXT, null), t2, bullets = [], titles = [];
      while ((t2 = w2.nextNode())) {
        var pe = t2.parentElement;
        if (/^\s*TakoLogs\s+3[0-9.]+\s*$/.test(t2.nodeValue || "")) titles.push(pe);
        else if (/^\s*•/.test(pe && pe.textContent || "") && pe && !pe.childElementCount && bullets.indexOf(pe) < 0) bullets.push(pe);
      }
      titles.forEach(function (x) { setText(x, "TakoLogs " + SITE_VERSION); });
      var lists = [], seen = [];
      bullets.forEach(function (b) { var p = b.parentElement, idx = seen.indexOf(p); if (idx < 0) { seen.push(p); lists.push([b]); } else lists[idx].push(b); });
      var n = NOTES[lang()];
      [n.nouv, n.corr].forEach(function (txts, li) {
        var group = lists[li]; if (!group) return;
        var tmpl = group[0], parent = tmpl.parentElement;
        /* éléments gérés par React : masqués, jamais retirés (un retrait ferait planter son prochain rendu) */
        group.forEach(function (b) { b.style.setProperty("display", "none", "important"); });
        txts.forEach(function (tx) { var c = tmpl.cloneNode(false); c.removeAttribute("style"); c.setAttribute("data-tl42-note", "1"); c.textContent = "• " + tx; parent.appendChild(c); });
      });
    } catch (e) {}
  }

  /* ---------- fiche substance : en-tête compact et visuel (fini les gros titres) ---------- */
  function substanceHero() {
    var th = document.querySelector("section.theater");
    if (!th) return;
    if (!th.classList.contains("tl-hero")) th.classList.add("tl-hero");
    var acts = th.querySelectorAll(".theater-act");
    var fr = lang() === "fr";
    var LABELS = fr
      ? ["🧪 Molécule", "💊 Dose courante", "⏱️ Durée", "🩺 Score de risque", "📈 Courbe des effets"]
      : ["🧪 Molecule", "💊 Common dose", "⏱️ Duration", "🩺 Risk score", "📈 Effect curve"];
    for (var i = 0; i < acts.length; i++) {
      var a = acts[i];
      var kind = a.classList.contains("theater-curve") ? 4 : a.querySelector(".theater-band") ? 2 : Math.min(i, 3);
      var lab = LABELS[kind];
      if (a.getAttribute("data-tl-label") !== lab) a.setAttribute("data-tl-label", lab);
      a.setAttribute("data-tl-kind", String(kind));
      if (kind === 3) {
        var t = a.querySelector(".theater-act-t");
        var v = t ? parseFloat(String(t.textContent).replace(",", ".")) : NaN;
        if (!isNaN(v)) { v = Math.max(0, Math.min(100, v)); var vs = String(Math.round(v)); if (a.getAttribute("data-tl-risk") !== vs) { a.setAttribute("data-tl-risk", vs); a.style.setProperty("--tl-v", vs); } }
      }
    }
  }

  /* ---------- journal : même journal que l'app iOS (journal-api.php) ---------- */
  var SYNC_META = "takologs-appsync";
  var syncing = false, lastSyncAt = 0, lastSyncTok = "";
  function authTok() { var a = load("takologs-v32-auth", null); return a && a.token ? String(a.token) : ""; }
  function journalKey() {
    var key = "takologs-ftp-journal";
    try { var s = localStorage.getItem("takologs-ftp-session"); var id = s ? JSON.parse(s).id : null; if (id) key = key + ":" + id; } catch (e) {}
    return key;
  }
  function stamp(x) { var t = Date.parse((x && (x.modifiedAt || x.lastTakenDate)) || ""); return isNaN(t) ? 0 : t; }
  function mergeJournal(local, remote, deleted) {
    var del = {}; (deleted || []).concat(remote.deleted || []).forEach(function (d) { del[String(d)] = 1; });
    var out = {}, k;
    for (k in remote) if (Object.prototype.hasOwnProperty.call(remote, k)) out[k] = remote[k];
    for (k in local) if (Object.prototype.hasOwnProperty.call(local, k)) out[k] = local[k];
    var map = {}, order = [];
    function put(e, fromRemote) {
      if (!e || typeof e !== "object") return;
      var id = String(e.id != null ? e.id : "");
      if (!id || del[id]) return;
      if (!map[id]) { map[id] = e; order.push(id); return; }
      var prev = map[id], win = fromRemote && stamp(e) > stamp(prev) ? e : prev, lose = win === e ? prev : e;
      var ings = (win.ingestions || []).slice(), seen = {};
      ings.forEach(function (g) { if (g && g.id != null) seen[String(g.id)] = 1; });
      (lose.ingestions || []).forEach(function (g) { if (g && g.id != null && !seen[String(g.id)]) { ings.push(g); seen[String(g.id)] = 1; } });
      var m = {}; for (var p in win) if (Object.prototype.hasOwnProperty.call(win, p)) m[p] = win[p];
      m.ingestions = ings; map[id] = m;
    }
    (local.experiences || []).forEach(function (e) { put(e, false); });
    (remote.experiences || []).forEach(function (e) { put(e, true); });
    out.experiences = order.map(function (id) { return map[id]; });
    var tol = {}, tOrder = [];
    (local.tolerance || []).concat(remote.tolerance || []).forEach(function (t) {
      if (!t || !t.substanceName) return;
      var n = String(t.substanceName).toLowerCase();
      if (!tol[n]) { tol[n] = t; tOrder.push(n); } else if (stamp(t) > stamp(tol[n])) tol[n] = t;
    });
    out.tolerance = tOrder.map(function (n) { return tol[n]; });
    var dl = {}; (remote.deleted || []).concat(local.deleted || [], deleted || []).forEach(function (d) { if (d != null) dl[String(d)] = 1; });
    out.deleted = Object.keys(dl).slice(-2000);
    return out;
  }
  function expIds(j) { return (j && j.experiences || []).map(function (e) { return e && e.id != null ? String(e.id) : ""; }).filter(Boolean); }
  function ingCount(j) { var n = 0; (j && j.experiences || []).forEach(function (e) { n += (e && e.ingestions || []).length; }); return n; }
  function appSync(force) {
    var tok = authTok();
    if (!tok || syncing || !window.fetch) return;
    var now = Date.now();
    if (!force && tok === lastSyncTok && now - lastSyncAt < 180000) return;
    syncing = true; lastSyncAt = now; lastSyncTok = tok;
    var hdr = { "Authorization": "Bearer " + tok };
    fetch("/journal-api.php", { headers: hdr, cache: "no-store" }).then(function (r) { return r.ok ? r.json() : null; }).then(function (res) {
      if (!res || res.ok === false) return;
      var remote = res.journal && typeof res.journal === "object" ? res.journal : {};
      var key = journalKey(), raw = null;
      try { raw = localStorage.getItem(key) || localStorage.getItem("takologs-ftp-journal"); } catch (e) {}
      var local = {}; try { local = raw ? JSON.parse(raw) || {} : {}; } catch (e) { local = {}; }
      var meta = load(SYNC_META, {}) || {};
      var mine = meta[tok.slice(0, 12)] || null;
      var curIds = {}; expIds(local).forEach(function (id) { curIds[id] = 1; });
      var removed = mine && mine.ids ? mine.ids.filter(function (id) { return !curIds[id]; }) : [];
      var merged = mergeJournal(local, remote, removed);
      var before = JSON.stringify(local.experiences || []), after = JSON.stringify(merged.experiences);
      var gained = merged.experiences.length > (local.experiences || []).length || ingCount(merged) > ingCount(local);
      if (before !== after) {
        try {
          if (raw && !localStorage.getItem("takologs-journal-backup-" + ymd(new Date()))) localStorage.setItem("takologs-journal-backup-" + ymd(new Date()), raw);
        } catch (e) {}
        var keep = {}; for (var p in local) if (Object.prototype.hasOwnProperty.call(local, p)) keep[p] = local[p];
        keep.experiences = merged.experiences; keep.tolerance = merged.tolerance;
        try { localStorage.setItem(key, JSON.stringify(keep)); if (key !== "takologs-ftp-journal" && localStorage.getItem("takologs-ftp-journal")) localStorage.setItem("takologs-ftp-journal", JSON.stringify(keep)); } catch (e) {}
      }
      meta[tok.slice(0, 12)] = { ids: expIds(merged), at: now }; save(SYNC_META, meta);
      var remoteSame = JSON.stringify(remote.experiences || []) === after && JSON.stringify(remote.tolerance || []) === JSON.stringify(merged.tolerance);
      var post = remoteSame ? Promise.resolve() : fetch("/journal-api.php", {
        method: "POST", headers: { "Authorization": "Bearer " + tok, "Content-Type": "application/json" },
        body: JSON.stringify({ token: tok, journal: merged, updatedAt: Math.floor(now / 1000) })
      }).catch(function () {});
      return post.then(function () {
        if (gained) {
          var last = 0; try { last = +sessionStorage.getItem("tl-appsync-reload") || 0; } catch (e) {}
          if (now - last > 120000) {
            try { sessionStorage.setItem("tl-appsync-reload", String(now)); } catch (e) {}
            toast(L("Journal synchronisé avec l’app ✓", "Journal synced with the app ✓"));
            setTimeout(function () { location.reload(); }, 1400);
          }
        }
      });
    }).catch(function () {}).then(function () { syncing = false; });
  }
  function toast(msg) {
    var t = document.createElement("div");
    t.className = "tl42-toast tl-glass";
    t.textContent = msg;
    document.body.appendChild(t);
    setTimeout(function () { t.remove(); }, 2600);
  }

  /* ---------- boucle ---------- */
  var busy = false, timer = null;
  function pass() {
    if (busy) return; busy = true;
    try { swapLogos(); favicon(); mount(); hub(); menus(); changelogCard(); substanceHero(); } catch (e) {} finally { busy = false; }
    try { var tk = authTok(); if (tk && tk !== lastSyncTok) appSync(true); } catch (e) {}
  }
  function soon() { clearTimeout(timer); timer = setTimeout(pass, 50); }
  function start() {
    try { new MutationObserver(soon).observe(document.body, { childList: true, subtree: true }); } catch (e) {}
    try { new MutationObserver(function () { favicon(); }).observe(document.head, { childList: true, subtree: true, attributes: true, attributeFilter: ["href"] }); } catch (e) {}
    try { new MutationObserver(function () { favicon(); }).observe(document.documentElement, { attributes: true, attributeFilter: ["style", "class"] }); } catch (e) {}
    window.addEventListener("hashchange", function () { mounted = null; soon(); });
    window.addEventListener("scroll", onScroll, { passive: true });
    document.addEventListener("click", onClick);
    document.addEventListener("submit", onSubmit, true);
    document.addEventListener("input", onInput);
    window.addEventListener("storage", function (e) { if (e.key === SEV || e.key === MEDS) { mounted = null; soon(); } });
    setInterval(medTick, 30000);
    setInterval(function () { appSync(false); }, 180000);
    document.addEventListener("visibilitychange", function () { if (document.visibilityState === "visible") appSync(false); });
    onScroll(); pass();
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start); else start();
})();
