// Lê a preferência antes da primeira pintura para evitar o clarão ao navegar à noite.
(() => {
  const root = document.documentElement;
  const system = matchMedia("(prefers-color-scheme: dark)");
  let choice;
  try { choice = localStorage.getItem("foca.theme"); } catch {}
  const apply = () => {
    const dark = choice ? choice === "dark" : system.matches;
    root.dataset.theme = dark ? "dark" : "light";
    document.querySelector(".tema")?.setAttribute("aria-pressed", String(dark));
    document.querySelector('meta[name="theme-color"]').content = dark ? "#071523" : "#eff6fc";
    document.querySelector('link[rel="icon"]').href = dark ? "/icone-noite.svg" : "/icone.svg?v=3";
  };
  apply();
  system.addEventListener("change", apply);
  addEventListener("DOMContentLoaded", () => {
    apply();
    const button = document.querySelector(".tema");
    let last;
    const toggle = () => {
      choice = root.dataset.theme === "dark" ? "light" : "dark";
      try { localStorage.setItem("foca.theme", choice); } catch {}
      apply();
    };
    // A onda: o navegador fotografa a tela e revela o tema novo num círculo que nasce no botão (só a placa de vídeo anima).
    button?.addEventListener("click", () => {
      if (!document.startViewTransition || matchMedia("(prefers-reduced-motion: reduce)").matches) return toggle();
      const r = button.getBoundingClientRect();
      const x = r.left + r.width / 2, y = r.top + r.height / 2;
      const radius = Math.hypot(Math.max(x, innerWidth - x), Math.max(y, innerHeight - y));
      root.classList.add("onda");
      const transition = last = document.startViewTransition(toggle);
      transition.ready.then(() => root.animate(
        { clipPath: [`circle(0 at ${x}px ${y}px)`, `circle(${radius}px at ${x}px ${y}px)`] },
        { duration: 650, easing: "cubic-bezier(.4,0,.2,1)", pseudoElement: "::view-transition-new(root)" }
      )).catch(() => {});
      // num clique rápido a onda anterior é cortada; só a última devolve as transições
      transition.finished.finally(() => { if (last === transition) root.classList.remove("onda"); });
    });
  });
  addEventListener("storage", e => {
    if (e.key === "foca.theme") { choice = e.newValue; apply(); }
  });
})();
