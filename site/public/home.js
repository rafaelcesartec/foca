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
const time = t => { const s = Math.round(t); return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`; };
// Os dois vídeos andam pelo primeiro: a barra e o relógio seguem o tempo dele, e o segundo é puxado quando escorrega.
function tick() {
  if (Math.abs(second.currentTime - first.currentTime) > .05) second.currentTime = first.currentTime;
  bar.value = first.currentTime;
  clock.textContent = `${time(first.currentTime)} / ${time(first.duration || +bar.max)}`;
  bar.setAttribute("aria-valuetext", clock.textContent);
  if (!first.paused) requestAnimationFrame(tick);
}
function update() {
  for (const video of videos) {
    if (play && visible && videos.every(v => v.readyState >= 2)) video.play().catch(() => frame.classList.add("pausado"));
    else video.pause();
  }
  frame.classList.toggle("pausado", !play);
}
first.addEventListener("play", tick);
first.addEventListener("loadedmetadata", () => { bar.max = first.duration; tick(); });
for (const video of videos) video.addEventListener("loadeddata", update, { once: true });
new IntersectionObserver(([entry]) => {
  visible = entry.isIntersecting;
  if (visible && first.preload === "none") {
    for (const video of videos) { video.preload = "auto"; video.load(); }
  }
  update();
}).observe(frame);
for (const target of [toggle, ...frame.querySelectorAll("figure")]) target.addEventListener("click", () => { play = !play; update(); });
bar.addEventListener("input", () => {
  for (const video of videos) video.currentTime = +bar.value;
  tick();
});
motion.addEventListener("change", () => { play = !motion.matches; update(); });
// "Ver demo" centra o bloco no espaço sob o menu: vídeos e controle inteiros, e o título junto quando couber.
document.querySelector(".ver").addEventListener("click", e => {
  e.preventDefault();
  const nav = document.querySelector(".nav").offsetHeight;
  let top = 0;  // pelo layout (offsetTop), sem o deslocamento da animação de entrada da seção
  for (let el = frame; el; el = el.offsetParent) top += el.offsetTop;
  scrollTo({ top: top - nav - Math.max(16, (innerHeight - nav - frame.offsetHeight) / 2) });
});
