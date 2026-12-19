// Страница игрока: вход, ожидание, вопрос, «Ответ принят», результат вопроса, итоги.
// Без фреймворков и внешних загрузок.
(function () {
  "use strict";
  var params = new URLSearchParams(location.search);
  var room = params.get("room") || "";
  var storeKey = "quiz.player." + room;
  var app = document.getElementById("app");
  var banner = document.getElementById("banner");
  var LETTERS = ["A", "B", "C", "D"];
  var TYPE_TITLES = {
    four_images: "Четыре картинки", image_choice: "Картинка + 4 ответа", image_input: "Картинка + ввод ответа",
    audio_choice: "Аудио + 4 ответа", video_choice: "Видео + 4 ответа"
  };

  var ws = null;
  var saved = load();
  var joined = false;
  var lobby = null;        // последнее лобби (режим и команды)
  var last = null;         // последнее состояние экрана
  var deadlineAt = null;   // локальный момент окончания вопроса
  var timerId = null;
  var retry = 0;
  var pendingChoice = null;

  function load() { try { return JSON.parse(localStorage.getItem(storeKey) || "null"); } catch (e) { return null; } }
  function save(v) { try { localStorage.setItem(storeKey, JSON.stringify(v)); } catch (e) {} }
  function forget() { try { localStorage.removeItem(storeKey); } catch (e) {} saved = null; }

  function esc(s) {
    return String(s == null ? "" : s).replace(/[&<>"']/g, function (c) {
      return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
    });
  }
  function fmtScore(v) { return (Math.round(v * 10) / 10).toString().replace(".", ","); }
  function clock(sec) { sec = Math.max(0, Math.floor(sec)); var s = sec % 60; return Math.floor(sec / 60) + ":" + (s < 10 ? "0" : "") + s; }
  function show(html) { app.innerHTML = html; app.classList.remove("fade"); void app.offsetWidth; app.classList.add("fade"); }
  function toast(text, isError) {
    banner.textContent = text; banner.classList.toggle("error", !!isError); banner.classList.remove("hidden");
    clearTimeout(toast.t); toast.t = setTimeout(function () { banner.classList.add("hidden"); }, 3500);
  }
  function send(obj) { if (ws && ws.readyState === 1) ws.send(JSON.stringify(obj)); }

  // ---------- Соединение ----------
  function connect() {
    if (!room) { show('<div class="big-status"><h1 class="display">Нет кода комнаты</h1><p class="muted">Отсканируйте QR-код на экране ведущего ещё раз.</p></div>'); return; }
    var proto = location.protocol === "https:" ? "wss://" : "ws://";
    ws = new WebSocket(proto + location.host + "/ws?room=" + encodeURIComponent(room));
    ws.onopen = function () {
      retry = 0;
      banner.classList.add("hidden");
      if (saved && saved.playerId) send({ t: "join", role: "player", playerId: saved.playerId, name: saved.name || "", team: saved.team || null });
    };
    ws.onmessage = function (e) { var m; try { m = JSON.parse(e.data); } catch (err) { return; } handle(m); };
    ws.onclose = function () {
      ws = null;
      joined = false;
      banner.textContent = "Нет связи с ведущим. Переподключаемся…"; banner.classList.remove("error"); banner.classList.remove("hidden");
      retry = Math.min(retry + 1, 5);
      setTimeout(connect, 800 * retry);
    };
  }

  function handle(m) {
    switch (m.t) {
      case "welcome":
        joined = true;
        saved = { playerId: m.playerId, name: m.name, team: m.team };
        save(saved);
        render();
        break;
      case "error":
        if (!joined && saved) { forget(); }   // сохранённый игрок не найден — входим заново
        toast(m.message, true);
        if (!joined) renderJoin(m.message);
        break;
      case "lobby":
        lobby = m;
        last = m;
        render();
        break;
      default:
        last = m;
        render();
    }
  }

  function render() {
    if (!joined) { renderJoin(); return; }
    if (!last) return;
    stopTimer();
    switch (last.t) {
      case "lobby": renderLobby(last); break;
      case "question": renderQuestion(last); break;
      case "locked": renderLocked(last); break;
      case "reveal": renderReveal(last); break;
      case "results": renderResults(last); break;
      case "waiting": show('<div class="big-status"><h1 class="display">' + esc(last.title) + '</h1><p class="muted">' + esc(last.subtitle) + "</p></div>"); break;
    }
  }

  // ---------- Экраны ----------
  function renderJoin(error) {
    if (saved && saved.playerId && !error) return; // ждём welcome после переподключения
    var mode = lobby ? lobby.mode : null;
    if (mode === "family") {
      show('<div class="big-status"><h1 class="display">' + esc(lobby.title) + '</h1><p class="muted">В этой игре отвечают вслух — телефон не нужен.</p></div>');
      return;
    }
    var teams = (lobby && lobby.teams) || [];
    var title = lobby ? esc(lobby.title) : "Квиз";
    var teamField = mode === "teams"
      ? '<div class="field"><label class="label" for="team">Команда</label><input class="input" id="team" list="teams" maxlength="24" autocomplete="off" placeholder="Название команды">' +
        '<datalist id="teams">' + teams.map(function (t) { return '<option value="' + esc(t) + '">'; }).join("") + "</datalist>" +
        '<p class="hint">Отвечает капитан — один телефон на команду.</p></div>'
      : "";
    show(
      '<header><div class="label">Вход в игру</div></header>' +
      '<h1 class="display">' + title + "</h1>" +
      '<form id="join" class="card" style="display:flex;flex-direction:column;gap:16px">' +
      '<div class="field"><label class="label" for="name">' + (mode === "teams" ? "Имя капитана" : "Ваше имя") + '</label>' +
      '<input class="input" id="name" maxlength="24" autocomplete="nickname" placeholder="Например, Аня" required></div>' +
      teamField +
      (error ? '<p class="bad" style="margin:0">' + esc(error) + "</p>" : "") +
      '<button class="btn primary" type="submit">Играть</button></form>'
    );
    var form = document.getElementById("join");
    var nameInput = document.getElementById("name");
    if (saved && saved.name) nameInput.value = saved.name;
    form.onsubmit = function (e) {
      e.preventDefault();
      var name = nameInput.value.trim();
      var teamInput = document.getElementById("team");
      var team = teamInput ? teamInput.value.trim() : null;
      if (!name) { nameInput.focus(); return; }
      if (teamInput && !team) { teamInput.focus(); return; }
      saved = null;
      send({ t: "join", role: "player", name: name, team: team });
    };
  }

  function renderLobby(m) {
    var count = (m.players || []).length;
    show(
      '<header><div class="label">' + esc(m.title) + "</div></header>" +
      '<div class="big-status"><div class="icon ok">✓</div><h1 class="display">Вы в игре</h1>' +
      '<p class="muted">' + esc(saved && saved.team ? "Команда «" + saved.team + "» · " : "") + esc(saved ? saved.name : "") + "</p>" +
      '<p class="hint">Ждём начала. Подключились: ' + count + "</p></div>"
    );
  }

  function header(m) {
    var color = "var(--t-" + m.type + ")";
    return '<header style="--qa:' + color + '"><span class="label" style="color:var(--text)">Вопрос ' + pad(m.index + 1) + " / " + pad(m.total) + "</span>" +
      '<span class="chip">' + esc(TYPE_TITLES[m.type] || "") + "</span>" +
      '<span class="timer" id="timer"></span></header>' +
      '<div class="progress" style="--qa:' + color + '"><div style="width:' + ((m.index + 1) / m.total * 100) + '%"></div></div>';
  }
  function pad(n) { return n < 10 ? "0" + n : "" + n; }

  function renderQuestion(m) {
    var color = "var(--t-" + m.type + ")";
    var body;
    if (m.answered) {
      var given = m.type === "image_input" ? esc(m.text || "") : LETTERS[m.choice] + (m.type === "four_images" ? "" : " — " + esc(m.options[m.choice] || ""));
      body = '<div class="big-status"><div class="icon ok">✓</div><h2 class="display">Ответ принят</h2><p>' + given + '</p><p class="hint">Смотрите на экран зала.</p></div>';
    } else if (m.type === "image_input") {
      body = '<form id="answer" class="card" style="display:flex;flex-direction:column;gap:14px">' +
        '<label class="label" for="text">Ваш ответ</label><input class="input" id="text" maxlength="120" autocomplete="off" enterkeyhint="send">' +
        '<button class="btn primary" type="submit" style="background:' + color + '">Ответить</button></form>';
    } else {
      var onlyLetters = m.type === "four_images";
      body = '<div class="options" style="--qa:' + color + '">' + m.options.map(function (o, i) {
        return '<button class="option' + (onlyLetters ? " only-letter" : "") + '" data-i="' + i + '" aria-label="Вариант ' + LETTERS[i] + (onlyLetters ? "" : ": " + esc(o)) + '">' +
          '<span class="letter">' + LETTERS[i] + "</span>" + (onlyLetters ? "" : '<span class="text">' + esc(o) + "</span>") + "</button>";
      }).join("") + "</div>" + (onlyLetters ? '<p class="hint">Картинки — на экране зала.</p>' : "");
    }
    show(header(m) + '<h2 class="display">' + esc(m.prompt) + "</h2>" + body);

    if (!m.answered) {
      if (m.type === "image_input") {
        var input = document.getElementById("text");
        document.getElementById("answer").onsubmit = function (e) {
          e.preventDefault();
          var text = input.value.trim();
          if (!text) { input.focus(); return; }
          send({ t: "answer", index: m.index, text: text });
        };
      } else {
        Array.prototype.forEach.call(app.querySelectorAll(".option"), function (b) {
          b.onclick = function () {
            var i = +b.getAttribute("data-i");
            pendingChoice = i;
            b.classList.add("selected");
            Array.prototype.forEach.call(app.querySelectorAll(".option"), function (x) { x.disabled = true; });
            send({ t: "answer", index: m.index, choice: i });
          };
        });
      }
    }
    startTimer(m);
  }

  function renderLocked(m) {
    show('<div class="big-status"><div class="icon warn">⏱</div><h2 class="display">Время вышло</h2><p class="muted">' +
      (m.answered ? "Ваш ответ принят. Ждём результата." : "Ответ не успели отправить.") + "</p></div>");
  }

  function renderReveal(m) {
    var you = m.you;
    var status = "";
    if (you) {
      status = !you.answered
        ? '<div class="big-status"><div class="icon muted">—</div><h2 class="display">Без ответа</h2></div>'
        : you.correct
          ? '<div class="big-status"><div class="icon ok">✓</div><h2 class="display ok">Верно!</h2><p class="mono">+' + fmtScore(you.points) + "</p></div>"
          : '<div class="big-status"><div class="icon bad">✕</div><h2 class="display bad">Неверно</h2></div>';
    }
    var answer = m.correctIndex != null && m.options && m.options.length
      ? LETTERS[m.correctIndex] + (m.options[m.correctIndex] ? " — " + esc(m.options[m.correctIndex]) : "")
      : esc(m.acceptedAnswer || "");
    show('<header><span class="label">Ответ на вопрос ' + (m.index + 1) + "</span></header>" + status +
      '<div class="card"><div class="label">Правильный ответ</div><p style="font-size:18px;font-weight:500;margin:8px 0 0">' + answer + "</p>" +
      (m.fact ? '<p class="hint" style="margin-bottom:0">' + esc(m.fact) + "</p>" : "") + "</div>" + yourPlace(m.scores));
  }

  function yourPlace(scores) {
    if (!scores || !scores.length) return "";
    for (var i = 0; i < scores.length; i++) if (scores[i].isYou) return '<p class="hint" style="text-align:center">Ваше место: ' + (i + 1) + " из " + scores.length + " · " + fmtScore(scores[i].score) + "</p>";
    return "";
  }

  function renderResults(m) {
    show('<header><span class="label" style="color:var(--accent)">' + esc(m.title) + "</span></header>" +
      (m.final ? '<h1 class="display">Спасибо за игру!</h1>' : "") +
      '<div class="scores">' + (m.scores || []).map(function (s, i) {
        return '<div class="score' + (s.isYou ? " you" : "") + '"><span class="place">' + (i + 1) + '</span><span class="name">' + esc(s.name) + '</span><span class="pts">' + fmtScore(s.score) + "</span></div>";
      }).join("") + "</div>");
  }

  // ---------- Таймер (считается от remaining: часы телефона могут отличаться) ----------
  function startTimer(m) {
    var el = document.getElementById("timer");
    if (!el) return;
    if (m.remaining == null) { el.textContent = ""; return; }
    if (m.paused) { el.textContent = "❚❚ " + clock(m.remaining); return; }
    deadlineAt = Date.now() + m.remaining * 1000;
    var tick = function () {
      var left = Math.max(0, Math.ceil((deadlineAt - Date.now()) / 1000));
      el.textContent = clock(left);
      el.classList.toggle("low", left <= 5);
      if (left <= 0) stopTimer();
    };
    tick();
    timerId = setInterval(tick, 250);
  }
  function stopTimer() { if (timerId) { clearInterval(timerId); timerId = null; } }

  connect();
})();
