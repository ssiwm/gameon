#!/usr/bin/env python3
"""Ślepy test dźwięku Stalkera (STALKER_PLAN.md ST6.4): z nagrań gry wycina sytuacje i składa z nich lokalną stronę HTML.

Pytanie za każdym razem to samo: co robi na końcu fragmentu? Cel planu: co najmniej 9 z 10 trafień z samego dźwięku. Nagrania to pełny
miks gry (kroki, głos, muzyka, pogłos, droga dźwięku po mapie) z trybu filmowego Godota, co do próbki zgodny z dziennikiem stanów.

    # okno, override.cfg QA (skill gameon-qa); po kolei każdy przypadek z CUTS, katalogi PRZYPADEK albo PRZYPADEK_MAPA
    godot --write-movie KATALOG/hunt/film.avi --fixed-fps 60 --resolution 960x540 --path prototype --script tools/shot_stalker.gd -- \\
        --host --nobot --nohud --mission=z1_m3 --out=KATALOG/hunt --case=hunt --every=100000
    python tools/stalker_quiz.py KATALOG --out KATALOG/slepy-test.html

Wycinki liczą się ze stanów w `log.txt`, więc po zmianie tempa AI wystarczy nagrać od nowa. Wszystkie dostają to samo wzmocnienie: zostają
takie różnice głośności jak w grze. Strona zawiera dźwięki z nagrań z licencją (audio_licensed/) — tylko do odsłuchu u siebie, nie do publikacji.
"""
import argparse
import base64
import json
import os
import subprocess
import sys
import tempfile

import numpy as np
import soundfile as sf

FPS = 60.0
SR = 48000
FADE = (0.04, 0.12)                 # s: wejście i wyjście wycinka
PEAK = 0.89                         # najgłośniejszy wycinek (−1 dBFS) wyznacza wspólne wzmocnienie…
GAIN_MAX = 8.0                      # …ale najwyżej ×8 (18 dB)

# Odpowiedzi: klucz → (nazwa, po czym poznać)
ANSWERS = {
    "lurk": ("Czatuje", "Rzadkie, ciche i mokre kroki, nad nimi równy szept. Motyw Stalkera w muzyce jeszcze nie gra, bo nie wie, gdzie jesteś."),
    "hunt": ("Poluje", "Szybkie, twarde kroki z szurnięciem ciągniętej nogi, a w muzyce jego motyw: im bliżej, tym mocniejsze serce."),
    "search": ("Szuka", "Stoi i węszy: trzy krótkie wdechy nosem albo jeden długi. Szept przycicha, a między wdechami jest cisza."),
    "windup": ("Zamierza się do ciosu", "Gwałtowny wdech, trzask stawów i narastający charkot, a szept milknie. Do ciosu zostaje mniej niż sekunda."),
    "light": ("Reaguje na światło", "Zdławiony wdech i krótki, wysoki pisk, gdy złapie go snop latarki. Zaraz ruszy na tego, kto świeci."),
    "bait": ("Daje się zwabić", "Zapowiedź ciosu urywa się zniekształconym piskiem, jakby z radia. Wabik zadziałał."),
    "stop": ("Pada pod ogniem", "Po serii strzałów ryk przez zaciśnięte zęby i uderzenie kolana o ziemię. To chwila na ucieczkę."),
    "emerge": ("Wychodzi ze ściany", "Pęka mur, sypie się gruz, a na końcu słychać krzyk. Krzyk pada, gdy głowa jest już na zewnątrz."),
    "leave": ("Odchodzi", "Długi wydech, potem kroki i szept cichną, a muzyka rozwiązuje motyw i serce zwalnia."),
}

# Wycinki: przypadek shot_stalker.gd → [(odpowiedź, początek, koniec, kadr)]; chwila = (zdarzenie albo „@stan”, które z kolei, przesunięcie s)
CUTS = {
    "hunt": [("hunt", ("@hunt", 0, 0.7), ("@windup", 0, -0.12), ("@windup", 0, -0.5)),
             ("windup", ("@windup", 0, -2.2), ("strike", 0, -0.03), ("strike", 0, -0.2)),
             ("windup", ("@windup", 1, -2.2), ("strike", 1, -0.03), ("strike", 1, -0.2))],
    "wake": [("hunt", ("@windup", 0, -4.2), ("@windup", 0, -0.12), ("@windup", 0, -0.5)),
             ("leave", ("@withdraw", 0, -0.2), ("@withdraw", 0, 5.4), ("@withdraw", 0, 1.2))],
    "lurk": [("lurk", ("@listen", 0, -4.0), ("@listen", 0, -0.1), ("@listen", 0, -0.4))],
    "search": [("search", ("@listen", 0, 0.2), ("@search", 0, 0.2), ("@listen", 0, 1.0)),
               ("search", ("@search", 0, 1.0), ("@search", 0, 5.2), ("@search", 0, 3.0)),
               ("search", ("@withdraw", 0, -4.4), ("@withdraw", 0, -0.1), ("@withdraw", 0, -1.0)),
               ("leave", ("@withdraw", 0, -0.2), ("@withdraw", 0, 5.9), ("@withdraw", 0, 1.2))],
    "light": [("light", ("flashlight", 0, -1.0), ("flashlight", 0, 1.9), ("lit", 0, 0.35))],
    "bait": [("bait", ("Q", 0, -1.2), ("Q", 0, 2.2), ("baited", 0, 0.5))],
    "cower": [("stop", ("shot1", 0, -0.5), ("@cower", 0, 2.0), ("@cower", 0, 0.8))],
    "emerge": [("emerge", ("@emerge", 0, 0.0), ("@emerge", 0, 2.5), ("@emerge", 0, 1.9))],
    "withdraw": [("leave", ("@withdraw", 0, -0.2), ("@withdraw", 0, 4.2), ("@withdraw", 0, 1.6))],
}


def read_log(path: str):
    """Dziennik shot_stalker.gd → (klatka filmu dla t = 0, [(t, stan, zdarzenia)])."""
    f0, rows = None, []
    with open(path, encoding="utf-8") as f:
        for line in f:
            kv = dict(x.split("=", 1) for x in line.split() if "=" in x)
            if line.startswith("setup"):
                f0 = int(kv["f0"]) - 1
            elif "t" in kv:
                rows.append((int(kv["t"]), kv["st"], [] if kv["ev"] == "-" else kv["ev"].split("+")))
    if f0 is None or not rows:
        raise SystemExit("%s: brak nagłówka albo klatek" % path)
    return f0, rows


def moment(rows, spec) -> float:
    """Chwila z CUTS w sekundach od t = 0."""
    what, nth, shift = spec
    if what.startswith("@"):
        hits = [t for (_, a, _), (t, b, _) in zip([(0, "", [])] + rows, rows) if b == what[1:] and a != b]
    else:
        hits = [t for t, _, ev in rows if any(e == what or (what == "Q" and e.startswith("Q")) for e in ev)]
    if len(hits) <= nth:
        raise LookupError("%s nr %d" % (what, nth + 1))
    return hits[nth] / FPS + shift


def movie_audio(avi: str) -> np.ndarray:
    fd, tmp = tempfile.mkstemp(suffix=".wav")
    os.close(fd)
    try:
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", avi, "-vn", "-ac", "2", "-ar", str(SR), "-c:a", "pcm_f32le", tmp], check=True)
        return sf.read(tmp, always_2d=True, dtype="float32")[0]
    finally:
        os.remove(tmp)


def cut(x: np.ndarray, a: float, b: float) -> np.ndarray:
    y = x[max(0, int(a * SR)):int(b * SR)].copy()
    for n, side in ((int(FADE[0] * SR), 1), (int(FADE[1] * SR), -1)):
        n = min(n, len(y))
        y[::side][:n] *= np.linspace(0.0, 1.0, n, dtype=np.float32)[:, None] ** 2
    return y


def uri(args: list, mime: str, suffix: str, data: bytes = b"") -> str:
    """Wynik ffmpeg (wejście: `data` na stdin albo z `args`) jako data URI."""
    fd, tmp = tempfile.mkstemp(suffix=suffix)
    os.close(fd)
    try:
        subprocess.run(["ffmpeg", "-v", "error", "-y"] + args + [tmp], input=data or None, check=True)
        return "data:%s;base64,%s" % (mime, base64.b64encode(open(tmp, "rb").read()).decode("ascii"))
    finally:
        os.remove(tmp)


def ogg(y: np.ndarray) -> str:
    return uri(["-f", "f32le", "-ar", str(SR), "-ac", "2", "-i", "pipe:0", "-c:a", "libvorbis", "-q:a", "5"], "audio/ogg", ".ogg", y.astype("<f4").tobytes())


def still(avi: str, at: float) -> str:
    """Kadr z nagrania po odpowiedzi: rozjaśniony, bo w ciemności gry widać mniej, niż słychać."""
    return uri(["-ss", "%.3f" % at, "-i", avi, "-frames:v", "1", "-vf", "scale=640:-2,eq=gamma=1.5", "-q:v", "6"], "image/jpeg", ".jpg")


PAGE = r"""<!doctype html>
<html lang="pl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Ślepy test: co robi Stalker? — Dead Air '87</title>
<style>
:root { --bg:#f4f2ee; --card:#fff; --ink:#1d1b18; --mute:#6b655c; --line:#d9d4ca; --acc:#a23b1f; --accink:#fff; --good:#2f7d4f; --bad:#b3261e; }
@media (prefers-color-scheme: dark) { :root { --bg:#16140f; --card:#211e18; --ink:#ece7dc; --mute:#9d968a; --line:#3a352b; --acc:#e0683f; --accink:#16140f; --good:#6fc48f; --bad:#f08a80; } }
* { box-sizing:border-box; }
body { margin:0; padding:24px 16px 60px; background:var(--bg); color:var(--ink); font:16px/1.5 system-ui, "Segoe UI", sans-serif; }
main { max-width:760px; margin:0 auto; }
h1 { font-size:22px; margin:0 0 6px; text-wrap:balance; } h2 { font-size:18px; margin:0 0 10px; }
p { margin:0 0 14px; max-width:66ch; } .mute { color:var(--mute); }
.card { background:var(--card); border:1px solid var(--line); border-radius:10px; padding:18px; margin:18px 0; }
button { font:inherit; color:var(--ink); background:transparent; border:1px solid var(--line); border-radius:8px; padding:10px 14px; cursor:pointer; min-height:44px; text-align:left; }
button:hover:not(:disabled) { border-color:var(--acc); } button:focus-visible { outline:2px solid var(--acc); outline-offset:2px; }
button:disabled { cursor:default; color:var(--mute); }
button.main { background:var(--acc); color:var(--accink); border-color:var(--acc); text-align:center; font-weight:600; }
.row { display:flex; gap:10px; flex-wrap:wrap; align-items:center; }
.answers { display:grid; grid-template-columns:repeat(auto-fit, minmax(210px, 1fr)); gap:8px; margin-top:16px; }
.answers kbd { font:12px ui-monospace, Consolas, monospace; color:var(--mute); margin-right:8px; }
.answers .good { border:2px solid var(--good); color:var(--ink); } .answers .bad { border:2px solid var(--bad); color:var(--ink); }
.verdict { margin-top:16px; min-height:24px; } .verdict strong.ok { color:var(--good); } .verdict strong.no { color:var(--bad); }
img { width:100%; height:auto; border-radius:8px; display:block; margin-top:12px; }
table { border-collapse:collapse; width:100%; margin:12px 0; } td, th { text-align:left; padding:7px 8px 7px 0; border-bottom:1px solid var(--line); vertical-align:top; }
</style></head><body><main>
<h1>Ślepy test: co robi Stalker?</h1>
<p class="mute">Załóż słuchawki. Każdy fragment to dźwięk z gry: kroki, głos i muzyka. Wybierz, co Stalker robi <b>na końcu</b> fragmentu. Możesz go powtarzać. Klawisze: spacja — odtwórz, 1–9 — odpowiedź, Enter — dalej.</p>
<div id="app"></div>
</main><script>
const CLIPS = __CLIPS__, ANSWERS = __ANSWERS__, KEYS = Object.keys(ANSWERS), N = Math.min(10, CLIPS.length), PASS = Math.ceil(N * 0.9);
const app = document.getElementById("app");
let quiz = [], at = 0, log = [], audio = null, done = false, plays = 0;
function shuffle(a) { for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; }
function el(tag, props, ...kids) { const e = Object.assign(document.createElement(tag), props || {}); kids.forEach(k => e.append(k)); return e; }
function begin() {
  const by = {}; shuffle(CLIPS.map((c, i) => i)).forEach(i => (by[CLIPS[i].a] = by[CLIPS[i].a] || []).push(i));
  const first = shuffle(Object.values(by).map(l => l[0])).slice(0, N), rest = shuffle(CLIPS.map((c, i) => i).filter(i => !first.includes(i)));
  quiz = shuffle(first.concat(rest.slice(0, N - first.length))); at = 0; log = []; ask();
}
function play() { if (audio) audio.pause(); audio = new Audio(CLIPS[quiz[at]].s); plays++; audio.play(); }
function ask() {
  done = false; plays = 0; app.innerHTML = "";
  const card = el("div", { className: "card" });
  card.append(el("h2", { textContent: "Fragment " + (at + 1) + " z " + N }));
  card.append(el("div", { className: "row" }, el("button", { className: "main", id: "play", textContent: "▶ Odtwórz", onclick: play }), el("span", { className: "mute", textContent: CLIPS[quiz[at]].d.toFixed(1).replace(".", ",") + " s" })));
  const grid = el("div", { className: "answers" });
  KEYS.forEach((k, i) => grid.append(el("button", { onclick: () => answer(k), id: "a_" + k }, el("kbd", { textContent: i + 1 }), ANSWERS[k][0])));
  card.append(grid, el("div", { className: "verdict", id: "verdict", ariaLive: "polite" }));
  app.append(card); document.getElementById("play").focus();
}
function answer(k) {
  if (done || !plays) return;                         // najpierw trzeba posłuchać
  done = true; const c = CLIPS[quiz[at]], ok = k === c.a; log.push({ c, k, ok, plays });
  KEYS.forEach(q => { const b = document.getElementById("a_" + q); b.disabled = true; if (q === c.a) b.className = "good"; else if (q === k) b.className = "bad"; });
  const v = document.getElementById("verdict"), next = el("button", { className: "main", textContent: at + 1 < N ? "Następny fragment" : "Wynik", onclick: forward });
  v.append(el("p", {}, el("strong", { className: ok ? "ok" : "no", textContent: ok ? "Dobrze. " : "Nie. " }), ANSWERS[c.a][0] + ". " + ANSWERS[c.a][1]), next, el("img", { src: c.i, alt: "Kadr z tej chwili gry: " + ANSWERS[c.a][0] }));
  next.focus();
}
function forward() { if (audio) audio.pause(); at++; at < N ? ask() : finish(); }
function finish() {
  const good = log.filter(r => r.ok).length; app.innerHTML = "";
  const card = el("div", { className: "card" }, el("h2", { textContent: "Wynik: " + good + " z " + N + (good >= PASS ? " — próg planu osiągnięty" : " — próg planu to " + PASS) }));
  const t = el("table", {}, el("tr", {}, el("th", { textContent: "Było" }), el("th", { textContent: "Twoja odpowiedź" }), el("th", { textContent: "Odsłuchań" })));
  log.forEach(r => t.append(el("tr", {}, el("td", { textContent: ANSWERS[r.c.a][0] }), el("td", { textContent: (r.ok ? "✓ " : "✗ ") + ANSWERS[r.k][0] }), el("td", { textContent: r.plays }))));
  const text = "Ślepy test Stalkera: " + good + "/" + N + "\n" + log.map(r => (r.ok ? "ok  " : "ŹLE ") + r.c.n + ": było „" + ANSWERS[r.c.a][0] + "”, odpowiedź „" + ANSWERS[r.k][0] + "”, odsłuchań " + r.plays).join("\n");
  card.append(t, el("div", { className: "row" }, el("button", { className: "main", textContent: "Jeszcze raz, inne fragmenty", onclick: begin }), el("button", { textContent: "Kopiuj wynik", onclick: e => { navigator.clipboard.writeText(text); e.target.textContent = "Skopiowano"; } })));
  app.append(card);
}
document.addEventListener("keydown", e => {
  if (e.key === " ") { e.preventDefault(); if (quiz.length && at < N && document.getElementById("play")) play(); }
  else if (/^[1-9]$/.test(e.key) && KEYS[e.key - 1] && document.getElementById("play")) answer(KEYS[e.key - 1]);
});
begin();
</script></body></html>
"""


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("dir", help="katalog z nagraniami: PRZYPADEK[_MAPA]/film.avi i log.txt")
    ap.add_argument("--out", required=True, help="strona HTML")
    ap.add_argument("--wav", default="", help="katalog: zapisz też wycinki jako WAV (pomiary)")
    a = ap.parse_args()
    clips, waves = [], []
    for name in sorted(os.listdir(a.dir)):
        d = os.path.join(a.dir, name)
        case = name.split("_")[0]
        avi = os.path.join(d, "film.avi")
        if case not in CUTS or not os.path.exists(avi):
            continue
        f0, rows = read_log(os.path.join(d, "log.txt"))
        x = movie_audio(avi)
        for n, (ans, t_a, t_b, t_i) in enumerate(CUTS[case]):
            try:
                ta, tb, ti = (moment(rows, s) for s in (t_a, t_b, t_i))
            except LookupError as e:
                print("   %s: pomijam „%s” — w nagraniu nie ma: %s" % (name, ANSWERS[ans][0], e))
                continue
            y = cut(x, f0 / FPS + ta, f0 / FPS + tb)
            waves.append(y)
            clips.append({"a": ans, "n": "%s/%d" % (name, n + 1), "d": round(len(y) / SR, 2), "i": still(avi, f0 / FPS + ti)})
    missing = [ANSWERS[k][0] for k in ANSWERS if k not in {c["a"] for c in clips}]
    if missing:
        sys.exit("brak nagrań dla: %s" % ", ".join(missing))
    gain = min(GAIN_MAX, PEAK / max(float(np.abs(y).max()) for y in waves))
    for c, y in zip(clips, waves):
        c["s"] = ogg(y * gain)
        rms = 20.0 * np.log10(max(float(np.sqrt(np.mean(y ** 2))) * gain, 1e-9))
        print("%-12s %-22s %4.1f s  %6.1f dB" % (c["n"], ANSWERS[c["a"]][0], c["d"], rms))
        if a.wav:
            os.makedirs(a.wav, exist_ok=True)
            sf.write(os.path.join(a.wav, "%s_%s.wav" % (c["n"].replace("/", "-"), c["a"])), y * gain, SR, subtype="PCM_16")
    html = PAGE.replace("__CLIPS__", json.dumps(clips)).replace("__ANSWERS__", json.dumps(ANSWERS, ensure_ascii=False))
    with open(a.out, "w", encoding="utf-8", newline="\n") as f:
        f.write(html)
    print("OK %s: %d fragmentów, wzmocnienie %.1f dB, %.1f MB" % (a.out, len(clips), 20.0 * np.log10(gain), os.path.getsize(a.out) / 1e6))


if __name__ == "__main__":
    main()
