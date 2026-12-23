const root = document.documentElement;
const $ = (id) => document.getElementById(id);
const words = {
  en: {
    title: "StepAway keeps your Mac awake",
    about: document.querySelector("meta[name=description]").content,
    job: "Cleaning up the tests",
    log: ["Read 214 files", "Running the tests", "Fixing an unreliable test", "Reworking a helper", "Running the tests again", "Updating the docs", "Checking types", "Writing up the changes"],
    demo: "Animation: a Mac turns black and keeps working while its owner is away. Someone comes close, and the camera takes a photo. When that person types, the Mac locks. The owner comes back and enters the password.",
    hold: "Pause the animation",
  },
  de: {
    title: "Nachtwache hält deinen Mac wach",
    about: "Nachtwache ist kostenlos. Es macht alle Bildschirme schwarz und hält deinen Mac wach. Kommt jemand näher, macht es Fotos. Bei der zweiten falschen Taste sperrt sich dein Mac.",
    job: "Tests aufräumen",
    log: ["214 Dateien gelesen", "Tests laufen", "Unzuverlässigen Test repariert", "Hilfsfunktion überarbeitet", "Tests laufen noch mal", "Doku aktualisiert", "Typen geprüft", "Änderungen zusammengefasst"],
    demo: "Animation: Ein Mac wird schwarz und arbeitet weiter, während die Besitzerin weg ist. Jemand kommt näher, und die Kamera macht ein Foto. Als die Person tippt, sperrt sich der Mac. Die Besitzerin kommt zurück und gibt ihr Passwort ein.",
    hold: "Animation anhalten",
  },
};
let lang = "en", progress = 38;

function work() {
  const lines = words[lang].log, at = Math.min(lines.length - 1, Math.floor(progress / 100 * lines.length));
  if ($("log").dataset.at !== lang + at) {
    $("log").dataset.at = lang + at;
    $("log").replaceChildren(...lines.slice(Math.max(0, at - 4), at + 1).map((t) => {
      const s = document.createElement("span");
      s.textContent = t;
      return s;
    }));
  }
  $("meter").style.width = `${progress}%`;
  $("part").setAttribute("stroke-dashoffset", 100 - progress);
}

/* Die Geschichte in Schritten: ab welcher Millisekunde gelten welche Klassen. */
const story = [
  [0, "me"], [900, "me point"], [1900, "me point click"], [2150, "me night"], [2900, "night"],
  [4200, "night near"], [5300, "night near snap"], [5450, "night near snap photo"], [7000, "night near photo key1"], [7250, "night near photo"],
  [7600, "night near photo key2"], [7850, "locked near photo"], [9500, "locked photo"], [10600, "locked me"],
  [11600, "locked me typing"], [12750, "locked me typing open"], [13300, "me done"],
], END = 16000;
let time = 0;
function show(ms) {
  time = ms;
  const now = story.findLast(([from]) => ms >= from)[1];
  if ($("demo").className !== now) $("demo").className = now;
  progress = Math.min(100, 38 + ms / 13300 * 62);
  work();
}

function setLanguage(next) {
  lang = next;
  root.lang = root.dataset.lang = next;
  document.title = words[next].title;
  $("nav").setAttribute("aria-label", next === "de" ? "Hauptnavigation" : "Main navigation");
  document.querySelector("meta[name=description]").content = words[next].about;
  document.querySelectorAll("[data-set]").forEach((b) => b.setAttribute("aria-pressed", b.dataset.set === next));
  $("job").textContent = words[next].job;
  $("stage").setAttribute("aria-label", words[next].demo);
  $("hold").setAttribute("aria-label", words[next].hold);
  work();
}

document.querySelectorAll("[data-set]").forEach((b) => b.addEventListener("click", () => setLanguage(b.dataset.set)));
/* Läuft im Kreis, solange man es sieht. Wer weniger Bewegung möchte, sieht ein ruhiges Bild und startet selbst. */
const hold = $("hold"), calm = matchMedia("(prefers-reduced-motion: reduce)").matches;
let seen = true, last = performance.now();
show(calm ? 7000 : 0);
hold.setAttribute("aria-pressed", calm);
hold.addEventListener("click", () => hold.setAttribute("aria-pressed", hold.getAttribute("aria-pressed") !== "true"));
new IntersectionObserver(([e]) => { seen = e.isIntersecting; }, { threshold: .2 }).observe($("demo"));
setInterval(() => {
  const now = performance.now(), step = Math.min(200, now - last);
  last = now;
  if (seen && !document.hidden && hold.getAttribute("aria-pressed") !== "true") show((time + step) % END);
}, 50);
/* Szenen laufen los, sobald man sie sieht, und noch einmal beim Darüberfahren. Das Video spielt nur im Blickfeld.
   Wer weniger Bewegung möchte, sieht ruhige Bilder und startet das Video selbst. */
if (!matchMedia("(prefers-reduced-motion: reduce)").matches) {
  const play = (scene) => { scene.classList.remove("play"); void scene.getBoundingClientRect(); scene.classList.add("play"); };
  const once = new IntersectionObserver((seen) => seen.forEach((e) => {
    if (e.isIntersecting) { once.unobserve(e.target); play(e.target); }
  }), { threshold: .6 });
  document.querySelectorAll("[data-scene]").forEach((scene) => { once.observe(scene); scene.addEventListener("mouseenter", () => play(scene)); });

  const stopped = new WeakSet(), byUs = new WeakSet(); // von Hand angehalten bleibt angehalten
  const watch = new IntersectionObserver((seen) => seen.forEach(({ target: film, isIntersecting }) => {
    if (isIntersecting) { if (!stopped.has(film)) film.play().catch(() => {}); }
    else if (!film.paused) { byUs.add(film); film.pause(); }
  }), { threshold: .4 });
  document.querySelectorAll("video").forEach((film) => {
    watch.observe(film);
    film.addEventListener("pause", () => { if (!byUs.delete(film)) stopped.add(film); });
    film.addEventListener("play", () => stopped.delete(film));
  });
}
const asked = new URLSearchParams(location.search).get("lang");
setLanguage(asked === "de" || (asked !== "en" && navigator.language.toLowerCase().startsWith("de")) ? "de" : "en");
