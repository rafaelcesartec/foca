const install = document.querySelector(".instalar");
document.addEventListener("click", e => {
  if (!install.contains(e.target)) install.open = false;
});
document.addEventListener("keydown", e => {
  if (e.key === "Escape" && install.open) {
    install.open = false;
    install.querySelector("summary").focus();
  }
});
install.addEventListener("toggle", () => {
  if (install.open) {
    const bottom = install.querySelector(".metodos").getBoundingClientRect().bottom;
    if (bottom + 24 > innerHeight) window.scrollBy(0, bottom + 24 - innerHeight);
  }
});

const motion = matchMedia("(prefers-reduced-motion: reduce)");
const frame = document.querySelector(".comparar");
const videos = [...frame.querySelectorAll("video")];
const [first, second] = videos;
const toggle = frame.querySelector(".play");
const bar = frame.querySelector(".controle input");
const clock = frame.querySelector(".hora");
let play = !motion.matches;
let visible = false;
let held = false;
let seeking = false;
const time = t => { const s = Math.round(t); return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`; };
function show(t) {
  clock.textContent = `${time(t)} / ${time(first.duration || +bar.max)}`;
  bar.setAttribute("aria-valuetext", clock.textContent);
}
// Os dois vídeos andam pelo primeiro: a barra e o relógio seguem o tempo dele, e o segundo é puxado quando escorrega.
function tick() {
  if (Math.abs(second.currentTime - first.currentTime) > .05) second.currentTime = first.currentTime;
  bar.value = first.currentTime;
  show(first.currentTime);
  if (!first.paused) requestAnimationFrame(tick);
}
function update() {
  for (const video of videos) {
    if (play && visible && !held && videos.every(v => v.readyState >= 2)) video.play().catch(() => frame.classList.add("pausado"));
    else video.pause();
  }
  frame.classList.toggle("pausado", !play);
}
first.addEventListener("play", tick);
first.addEventListener("loadedmetadata", () => { bar.max = first.duration; tick(); });
for (const video of videos) video.addEventListener("loadeddata", update, { once: true });
// Nada do comparativo disputa com o topo: capas e vídeos só vêm depois que a página carregou e quando ele está a ponto de aparecer.
const near = new IntersectionObserver(([entry]) => {
  if (!entry.isIntersecting) return;
  near.disconnect();
  for (const video of videos) { video.poster = video.dataset.poster; video.preload = "auto"; video.load(); }
}, { rootMargin: "0px 0px 25% 0px" });
if (document.readyState === "complete") near.observe(frame);
else addEventListener("load", () => near.observe(frame), { once: true });
new IntersectionObserver(([entry]) => {
  visible = entry.isIntersecting;
  update();
}).observe(frame);
for (const target of [toggle, ...videos]) target.addEventListener("click", () => { play = !play; update(); });
// Os dois vão ao quadro sob a barra; um salto por vez, sempre para a posição mais nova, para a prévia acompanhar o arraste.
function seek() {
  show(+bar.value);
  if (seeking) return;
  const t = +bar.value;
  for (const video of videos) video.currentTime = t;
  if (first.readyState < 1) return;
  seeking = true;
  Promise.all(videos.map(v => new Promise(r => v.addEventListener("seeked", r, { once: true })))).then(() => {
    seeking = false;
    if (+bar.value !== t) seek();
  });
}
bar.addEventListener("input", seek);
// Segurando a barra, os vídeos param e ela fica onde o dedo está; ao soltar, voltam a tocar se tocavam.
bar.addEventListener("pointerdown", () => { held = true; update(); });
addEventListener("pointerup", () => { if (held) { held = false; update(); } });
addEventListener("pointercancel", () => { if (held) { held = false; update(); } });
motion.addEventListener("change", () => { play = !motion.matches; update(); });
// "Ver demo" centra o bloco no espaço sob o menu: vídeos e controle inteiros, e o título junto quando couber.
document.querySelector(".ver").addEventListener("click", e => {
  e.preventDefault();
  const nav = document.querySelector(".nav").offsetHeight;
  let top = 0;  // pelo layout (offsetTop), sem o deslocamento da animação de entrada da seção
  for (let el = frame; el; el = el.offsetParent) top += el.offsetTop;
  scrollTo({ top: top - nav - Math.max(16, (innerHeight - nav - frame.offsetHeight) / 2) });
});
