// Экран зала для браузера смарт-ТВ: повторяет нативную вёрстку (холст 1920×1080).
(function () {
  "use strict";
  var room = new URLSearchParams(location.search).get("room") || "";
  var hall = document.getElementById("hall");
  var audio = document.getElementById("audio");
  var soundOverlay = document.getElementById("sound");
  var LETTERS = ["A", "B", "C", "D"];
  var TITLES = { fourImages: "Четыре картинки", imageChoice: "Картинка + 4 ответа", imageInput: "Картинка + ввод ответа", audioChoice: "Аудио + 4 ответа", videoChoice: "Видео + 4 ответа" };
  var WIRE = { fourImages: "four_images", imageChoice: "image_choice", imageInput: "image_input", audioChoice: "audio_choice", videoChoice: "video_choice" };
  var LEVEL = { easy: 1, medium: 2, hard: 3 };
  var ws = null, retry = 0, state = null, mediaCommand = null, renderedKey = null, stopAt = null, clipLen = 0, clipStart = 0;
  var paths = {}; // id → путь с расширением (из preload)

  function esc(s) { return String(s == null ? "" : s).replace(/[&<>"']/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]; }); }
  function pad(n) { return n < 10 ? "0" + n : "" + n; }
  function clock(sec) { sec = Math.max(0, Math.floor(sec)); var s = sec % 60; return Math.floor(sec / 60) + ":" + (s < 10 ? "0" : "") + s; }
  function fmt(v) { return (Math.round(v * 10) / 10).toString().replace(".", ","); }
  function mediaURL(id) { return paths[id] || ("/media/" + id); }

  function fit() {
    var s = Math.min(window.innerWidth / 1920, window.innerHeight / 1080);
    hall.style.transform = "translate(" + (window.innerWidth - 1920 * s) / 2 + "px," + (window.innerHeight - 1080 * s) / 2 + "px) scale(" + s + ")";
  }
  window.addEventListener("resize", fit); fit();

  function connect() {
    ws = new WebSocket("ws://" + location.host + "/ws?room=" + encodeURIComponent(room));
    ws.onopen = function () { retry = 0; ws.send(JSON.stringify({ t: "join", role: "hall" })); };
    ws.onmessage = function (e) { var m; try { m = JSON.parse(e.data); } catch (err) { return; } handle(m); };
    ws.onclose = function () { retry = Math.min(retry + 1, 5); setTimeout(connect, 1000 * retry); };
  }

  function handle(m) {
    if (m.t === "preload") { preload(m.assets || []); return; }
    if (m.t === "error") { hall.innerHTML = '<div class="center"><h1>' + esc(m.message) + "</h1></div>"; return; }
    if (m.t !== "hall") return;
    var prevCommand = mediaCommand;
    state = m.state;
    mediaCommand = m.mediaCommand;
    render();
    if (prevCommand !== null && m.mediaCommand !== prevCommand) playClip();
  }

  // ---------- Предзагрузка: файлы попадают в кэш браузера заранее ----------
  function preload(assets) {
    var loaded = 0, total = assets.length;
    assets.forEach(function (a) { paths[a.id] = a.path; });
    var report = function () { if (ws && ws.readyState === 1) ws.send(JSON.stringify({ t: "ready", loaded: loaded, total: total })); };
    report();
    assets.forEach(function (a) {
      fetch(a.path, { cache: "force-cache" }).then(function (r) { return r.blob(); })
        .then(function () { loaded++; report(); }, function () { report(); });
    });
  }

  // ---------- Отрисовка ----------
  function render() {
    if (!state) return;
    var key;
    if (state.kind === "question") {
      var q = state.question;
      key = q.questionID + (q.reveal ? ":r" : "");
      if (key !== renderedKey) { hall.innerHTML = questionHTML(q); renderedKey = key; attachMedia(q); }
      updateLive(q);
    } else if (state.kind === "leaderboard") {
      hall.innerHTML = boardHTML(state.leaderboard); renderedKey = null; stopMedia();
    } else {
      hall.innerHTML = '<div class="center"><div class="stripes">' + ["four_images", "image_choice", "image_input", "audio_choice", "video_choice"].map(function (t) { return '<span style="background:var(--t-' + t + ')"></span>'; }).join("") +
        "</div><h1>" + esc(state.title) + '</h1><div class="sub">' + esc(state.subtitle) + "</div></div>";
      renderedKey = null; stopMedia();
    }
  }

  function questionHTML(q) {
    var color = "var(--t-" + WIRE[q.type] + ")";
    var bars = [1, 2, 3].map(function (l) { return '<span class="' + (l <= LEVEL[q.difficulty] ? "on" : "") + '" style="height:' + (14 + l * 8) + 'px"></span>'; }).join("");
    var top = '<div class="top"><span class="counter">Вопрос ' + pad(q.index + 1) + " / " + pad(q.total) + '</span><span class="type">' + esc(TITLES[q.type]) + '</span><span class="bars">' + bars + '</span><span class="spacer"></span><span class="answered" id="answered"></span><span class="clock" id="clock"></span></div>';
    var body = '<div class="content">' + contentHTML(q) + "</div>";
    var fact = q.reveal && q.reveal.fact ? '<div class="fact">' + esc(q.reveal.fact) + "</div>" : "";
    return '<div style="--qa:' + color + ';display:flex;flex-direction:column;height:100%">' + top + body + fact +
      '<div class="progress"><div style="width:' + ((q.index + 1) / q.total * 100) + '%"></div></div></div>';
  }

  function media(q, slot) { for (var i = 0; i < q.media.length; i++) if (q.media[i].slot === slot) return q.media[i]; return null; }
  function imageBox(ref, extra) { return '<div class="media ' + (extra || "") + '">' + (ref ? '<img alt="" src="' + mediaURL(ref.id) + '">' : "") + "</div>"; }
  function answers(q, height) {
    return q.options.slice(0, 4).map(function (o, i) {
      var cls = q.reveal ? (q.reveal.correctIndex === i ? " correct" : " dim") : "";
      return '<div class="answer' + cls + '" style="height:' + height + 'px"><span class="l">' + LETTERS[i] + "</span><span>" + esc(o) + "</span></div>";
    }).join("");
  }

  function contentHTML(q) {
    switch (q.type) {
      case "fourImages":
        return '<div class="col"><h2 class="title">' + esc(q.prompt) + '</h2><div class="four">' + [0, 1, 2, 3].map(function (s) {
          var cls = q.reveal ? (q.reveal.correctIndex === s ? " correct" : " dim") : "";
          return '<div class="slot' + cls + '">' + imageBox(media(q, s), "fill") + '<div class="badge">' + LETTERS[s] + "</div></div>";
        }).join("") + "</div></div>";
      case "imageChoice":
        return '<div style="width:900px;padding-bottom:48px;display:flex">' + imageBox(media(q, 0)).replace('class="media ', 'style="flex:1" class="media ') + "</div>" +
          '<div class="col"><h2 class="title" style="font-size:48px">' + esc(q.prompt) + "</h2>" + answers(q, 104) + "</div>";
      case "imageInput":
        var ans = q.reveal && q.reveal.acceptedAnswer
          ? '<div class="accepted" style="color:var(--qa);border:2px solid var(--qa);background:color-mix(in srgb,var(--qa) 10%,var(--surface))">✓ <span class="title" style="font-size:48px;margin:0">' + esc(q.reveal.acceptedAnswer) + "</span></div>"
          : '<div class="accepted" style="background:var(--surface);border:1px solid var(--line)"><span class="answered" style="color:var(--text);font-size:28px" id="inputState">Ответы принимаются</span></div>';
        return '<div style="width:900px;padding-bottom:48px;display:flex">' + imageBox(media(q, 0)).replace('class="media ', 'style="flex:1" class="media ') + "</div>" +
          '<div class="col"><h2 class="title">' + esc(q.prompt) + '</h2><p style="font-size:30px;color:var(--muted);margin:0">Ответ вводится текстом</p>' + ans + "</div>";
      case "audioChoice":
        var wave = ""; for (var i = 0; i < 64; i++) wave += '<span data-b="' + i + '" style="height:' + (24 + ((i * 37 + q.index * 11) % 76)) + 'px"></span>';
        return '<div class="col" style="gap:44px"><h2 class="title">' + esc(q.prompt) + '</h2><div class="player"><div class="play" id="playIcon">▶</div><div class="wave" id="wave">' + wave +
          '</div><span class="clock" style="font-size:34px" id="audioTime">' + (media(q, 0) ? "0:00" : "Без аудио") + '</span></div><div class="grid2">' + answers(q, 112) + "</div></div>";
      case "videoChoice":
        return '<div style="width:960px;display:flex;flex-direction:column;gap:20px"><div class="media" style="aspect-ratio:16/9;background:#000">' +
          (media(q, 0) ? '<video id="video" playsinline preload="auto" src="' + mediaURL(media(q, 0).id) + '"></video>' : "") +
          '</div><div class="progress" style="height:8px;border-radius:4px"><div id="vbar" style="width:0"></div></div></div>' +
          '<div class="col"><h2 class="title" style="font-size:44px">' + esc(q.prompt) + "</h2>" + answers(q, 96) + "</div>";
    }
    return "";
  }

  function boardHTML(b) {
    return '<div class="board"><div class="heading">' + esc(b.title) + "</div>" + b.rows.slice(0, 10).map(function (r, i) {
      return '<div class="row' + (i === 0 ? " first" : "") + '"><span class="p">' + (i + 1) + '</span><span class="n">' + esc(r.name) + '</span><span class="s">' + fmt(r.score) + "</span></div>";
    }).join("") + "</div>";
  }

  function updateLive(q) {
    var clockEl = document.getElementById("clock");
    if (clockEl) {
      if (q.reveal) { clockEl.textContent = "Ответ"; clockEl.style.color = "var(--qa)"; clockEl.style.fontSize = "26px"; }
      else if (q.remaining === 0) { clockEl.textContent = "Время вышло"; clockEl.style.color = "var(--warning)"; clockEl.style.fontSize = "26px"; }
      else if (q.remaining != null) { clockEl.textContent = (q.isPaused ? "❚❚ " : "") + clock(q.remaining); clockEl.classList.toggle("low", q.remaining <= 5); }
      else clockEl.textContent = "";
    }
    var answeredEl = document.getElementById("answered");
    if (answeredEl) answeredEl.textContent = (q.answeredCount != null && q.participantCount) ? "Ответили " + q.answeredCount + " из " + q.participantCount : "";
    var inputState = document.getElementById("inputState");
    if (inputState && q.remaining === 0) inputState.textContent = "Приём ответов закрыт";
  }

  // ---------- Медиа ----------
  function currentRef() {
    if (!state || state.kind !== "question") return null;
    var q = state.question;
    if (q.type !== "audioChoice" && q.type !== "videoChoice") return null;
    return media(q, 0);
  }

  function attachMedia(q) {
    stopMedia();
    var ref = currentRef();
    if (!ref) return;
    if (q.type === "audioChoice") { audio.src = mediaURL(ref.id); audio.load(); }
    var video = document.getElementById("video");
    if (video) {
      video.addEventListener("loadedmetadata", function () { video.currentTime = ref.clipStart || 0; }, { once: true });
    }
  }

  function element() { return document.getElementById("video") || audio; }

  function playClip() {
    var ref = currentRef();
    if (!ref) return;
    var el = element();
    clipStart = ref.clipStart || 0;
    stopAt = ref.clipEnd != null ? ref.clipEnd : clipStart + 30;
    clipLen = stopAt - clipStart;
    try { el.currentTime = clipStart; } catch (e) {}
    var p = el.play();
    if (p && p.catch) p.catch(function () { soundOverlay.classList.remove("hidden"); });
  }

  function stopMedia() {
    stopAt = null;
    try { audio.pause(); } catch (e) {}
    var v = document.getElementById("video"); if (v) try { v.pause(); } catch (e) {}
  }

  function onTime(e) {
    var el = e.target;
    if (stopAt == null) return;
    var elapsed = Math.max(0, el.currentTime - clipStart);
    if (el.currentTime >= stopAt) { el.pause(); stopAt = null; elapsed = clipLen; }
    var progress = clipLen > 0 ? Math.min(1, elapsed / clipLen) : 0;
    var bar = document.getElementById("vbar"); if (bar) bar.style.width = (progress * 100) + "%";
    var t = document.getElementById("audioTime"); if (t) t.textContent = clock(elapsed) + " / " + clock(clipLen);
    var icon = document.getElementById("playIcon"); if (icon) icon.textContent = el.paused ? "▶" : "❚❚";
    var wave = document.getElementById("wave");
    if (wave) Array.prototype.forEach.call(wave.children, function (b, i) { b.classList.toggle("on", i / 64 < progress); });
  }
  document.addEventListener("timeupdate", onTime, true);

  document.getElementById("soundBtn").onclick = function () { soundOverlay.classList.add("hidden"); playClip(); };

  if (!room) { hall.innerHTML = '<div class="center"><h1>Нет кода комнаты</h1><div class="sub">Откройте ссылку с пульта ведущего</div></div>'; return; }
  connect();
})();
