// What every page shares: the language, the colour theme and the words in the header.
{
const root = document.documentElement;
const store = (k, v) => { try { if (v === undefined) return localStorage[k]; localStorage[k] = v } catch {} };
const TH = {}, EN = { skip: "Skip to content", n0: "Tour", n1: "How to connect", n2: "On a phone", n3: "Security", n4: "Download", n5: "User guide", src: "Source code on GitHub", top: "Back to top", home: "Home" };
const nodes = [...document.querySelectorAll("[data-i]")];
nodes.forEach(n => TH[n.dataset.i] = n.textContent);
const SITE = window.SITE = {
  lang: store("lang") || (/^th/i.test(navigator.language) ? "th" : "en"),
  L: (th, en) => SITE.lang === "th" ? th : en,
  store,
  /** Adds a page's English words, then draws it now and at each change of language. */
  start(words, title, draw) {
    Object.assign(EN, words);
    const all = () => {
      root.lang = SITE.lang;
      document.title = SITE.L(...title);
      nodes.forEach(n => n.textContent = SITE.L(TH, EN)[n.dataset.i] ?? n.textContent);
      const b = document.getElementById("lang"); b.textContent = SITE.L("English", "ไทย"); b.lang = SITE.L("en", "th");
      theme(); draw();
    };
    document.getElementById("lang").onclick = () => { SITE.lang = SITE.L("en", "th"); store("lang", SITE.lang); all() };
    all();
  }
};
const theme = () => {
  const dark = root.dataset.theme ? root.dataset.theme === "dark" : matchMedia("(prefers-color-scheme:dark)").matches;
  document.getElementById("theme").setAttribute("aria-label", SITE.L("โทนสี", "Colour theme"));
  document.querySelectorAll("#theme button").forEach(b => { const k = b.dataset.t === "dark"; b.setAttribute("aria-pressed", k === dark); b.title = k ? SITE.L("โทนมืด", "Dark") : SITE.L("โทนสว่าง", "Light"); b.setAttribute("aria-label", b.title) });
};
document.querySelectorAll("#theme button").forEach(b => b.onclick = () => { root.dataset.theme = b.dataset.t; store("theme", b.dataset.t); theme() });
matchMedia("(prefers-color-scheme:dark)").addEventListener("change", theme);
}
