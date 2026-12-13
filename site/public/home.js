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
for (const frame of document.querySelectorAll(".comparar, .quadro")) {
  const videos = [...frame.querySelectorAll("video")];
  const [first, second] = videos;
  const toggle = frame.querySelector(".play");
  let play = !motion.matches;
  let visible = false;
  function update() {
    for (const video of videos) {
      if (play && visible && frame.classList.contains("pronto")) video.play().catch(() => frame.classList.add("pausado"));
      else video.pause();
    }
    frame.classList.toggle("pausado", !play);
  }
  function ready() {
    if (videos.every(v => v.readyState >= 2)) {
      frame.classList.add("pronto");
      if (second) document.querySelector(".modos").hidden = false;
      update();
    }
  }
  for (const video of videos) video.addEventListener("loadeddata", ready, { once: true });
  new IntersectionObserver(([entry]) => {
    visible = entry.isIntersecting;
    if (visible && first.preload === "none") {
      for (const video of videos) { video.preload = "auto"; video.load(); }
    }
    update();
  }).observe(frame);
  toggle.addEventListener("click", () => { play = first.paused; update(); });
  motion.addEventListener("change", () => { play = !motion.matches; update(); });
  if (second) {
    first.addEventListener("timeupdate", () => {
      if (Math.abs(second.currentTime - first.currentTime) > .08) second.currentTime = first.currentTime;
    });
    const slider = frame.querySelector("input");
    const buttons = document.querySelectorAll(".modos button");
    function show(cut) {
      slider.hidden = cut !== "50";
      slider.value = cut;
      frame.style.setProperty("--corte", cut + "%");
      for (const button of buttons) button.setAttribute("aria-pressed", button.dataset.cut === cut);
    }
    for (const button of buttons) button.addEventListener("click", () => show(button.dataset.cut));
    show("0");
    slider.addEventListener("input", () => frame.style.setProperty("--corte", slider.value + "%"));
  }
}
