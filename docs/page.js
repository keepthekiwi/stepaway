const root = document.documentElement;
const $ = (id) => document.getElementById(id);
const words = {
  en: {
    title: "StepAway: leave your Mac, your agents keep working",
    about: document.querySelector("meta[name=description]").content,
    job: "Agent: tidy up the test suite",
    log: ["Reading 214 files", "Running tests", "Fixing a flaky test", "Rewriting a helper", "Running tests again", "Updating the docs", "Checking types", "Writing a summary"],
    leave: "Step away", unlock: "Enter your password",
    on: "Your agent is working and you want a coffee. Step away. (This is a simplified demo.)",
    black: (p) => `Black for everyone else. Behind it, your agent is at ${p}%. Click G three times to come back, or be nosy and try another key.`,
    count: (n) => n === 1 ? "Once. Two more." : "Twice. One more.",
    wrong: "Photo taken. One more wrong key and the Mac locks.",
    locked: (p) => `Locked. Now the Mac has to be unlocked as usual. It stays awake, and your agent is at ${p}%.`,
    back: (n, p) => `Welcome back. Your agent is at ${p}%.` + (n ? ` ${n === 1 ? "1 photo" : `${n} photos`} taken while you were away.` : ""),
  },
  de: {
    title: "Nachtwache: Geh weg vom Mac, deine Agenten arbeiten weiter",
    about: "Nachtwache (StepAway) ist eine kleine, kostenlose Mac-App. Sie macht deine Bildschirme schwarz, während deine Agenten weiterarbeiten, macht ein Foto, wenn jemand nah kommt, und sperrt deinen Mac ab der zweiten falschen Taste.",
    job: "Agent: Tests aufräumen",
    log: ["214 Dateien gelesen", "Tests laufen", "Wackeligen Test repariert", "Hilfsfunktion neu geschrieben", "Tests laufen noch einmal", "Doku aktualisiert", "Typen geprüft", "Zusammenfassung geschrieben"],
    leave: "Weggehen", unlock: "Passwort eingeben",
    on: "Dein Agent arbeitet, und du willst einen Kaffee. Geh ruhig weg. (Das ist eine vereinfachte Demo.)",
    black: (p) => `Schwarz für alle anderen. Dahinter ist dein Agent bei ${p} %. Klick dreimal auf G, um zurückzukommen, oder sei neugierig und nimm eine andere Taste.`,
    count: (n) => n === 1 ? "Einmal. Noch zweimal." : "Zweimal. Noch einmal.",
    wrong: "Foto gemacht. Noch eine falsche Taste, und der Mac wird gesperrt.",
    locked: (p) => `Gesperrt. Jetzt muss der Mac wie gewohnt entsperrt werden. Er bleibt wach, und dein Agent ist bei ${p} %.`,
    back: (n, p) => `Willkommen zurück. Dein Agent ist bei ${p} %.` + (n ? ` ${n === 1 ? "1 Foto" : `${n} Fotos`} gemacht, während du weg warst.` : ""),
  },
};
let lang = "en", state = "on", progress = 38, right = 0, wrong = 0, photos = 0, say = (w) => w.on;

function button(text, onClick, main) {
  const b = document.createElement("button");
  b.type = "button";
  b.textContent = text;
  if (main) b.className = "main";
  b.addEventListener("click", onClick);
  return b;
}

/* Zeichnet nur, was sich geändert hat, damit der Tastaturfokus auf den Knöpfen bleibt. */
let drawn = "";
function render() {
  const w = words[lang];
  $("demo").dataset.state = state;
  $("job").textContent = w.job;
  const text = say(w, progress);
  if ($("say").textContent !== text) $("say").textContent = text;
  if (drawn === lang + state) return;
  const hadFocus = $("keys").contains(document.activeElement);
  drawn = lang + state;
  $("keys").replaceChildren(...(state === "on" ? [button(w.leave, leave, true)]
    : state === "locked" ? [button(w.unlock, back, true)]
    : ["G", "H", "K", "␣"].map((k) => {
      const b = button(k, () => press(k === "G"));
      if (k === "␣") b.setAttribute("aria-label", lang === "de" ? "Leertaste" : "Space");
      return b;
    })));
  if (hadFocus) $("keys").firstChild.focus();
}

function work() {
  const lines = words[lang].log, at = Math.floor(progress / 100 * lines.length);
  $("log").replaceChildren(...lines.slice(Math.max(0, at - 4), at + 1).map((t) => {
    const s = document.createElement("span");
    s.textContent = t;
    return s;
  }));
  $("meter").style.width = `${progress}%`;
}

function leave() {
  if (progress >= 90) { progress = 38; work(); }
  state = "black"; right = wrong = photos = 0;
  const p = progress;
  say = (w) => w.black(p);
  render();
}

function press(isRight) {
  if (isRight) {
    right += 1;
    const n = right;
    if (n === 3) return back();
    say = (w) => w.count(n);
  } else {
    right = 0; wrong += 1;
    if (wrong === 1) { photos += 1; flash(); }
    if (wrong === 2) { const p = progress; state = "locked"; say = (w) => w.locked(p); }
    else say = (w) => w.wrong;
  }
  render();
}

function back() {
  const n = photos, p = progress;
  state = "on"; say = (w) => w.back(n, p);
  render();
}

function flash() {
  const f = $("flash");
  f.classList.remove("on");
  void f.offsetWidth;
  f.classList.add("on");
}

function setLanguage(next) {
  lang = next;
  root.lang = root.dataset.lang = next;
  document.title = words[next].title;
  document.querySelector("meta[name=description]").content = words[next].about;
  document.querySelectorAll("[data-set]").forEach((b) => b.setAttribute("aria-pressed", b.dataset.set === next));
  render();
  work();
}

document.querySelectorAll("[data-set]").forEach((b) => b.addEventListener("click", () => setLanguage(b.dataset.set)));
/* Ein Durchlauf, dann Ruhe. Wer weniger Bewegung möchte, sieht den Stand ohne Animation. */
if (!matchMedia("(prefers-reduced-motion: reduce)").matches) {
  setInterval(() => { if (progress < 100) { progress += 1; work(); } }, 900);
}
const asked = new URLSearchParams(location.search).get("lang");
setLanguage(asked === "de" || (asked !== "en" && navigator.language.toLowerCase().startsWith("de")) ? "de" : "en");
