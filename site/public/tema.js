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
    const footer = document.querySelector(".rodape");
    let last;
    const toggle = () => {
      choice = root.dataset.theme === "dark" ? "light" : "dark";
      try { localStorage.setItem("foca.theme", choice); } catch {}
      apply();
    };
    // A captura do tema antigo é estática. Só a paisagem visível precisa continuar animada por cima dela.
    function liveScene(x, y) {
      if (!footer) return;
      const sky = Math.max(footer.querySelector(".base").getBoundingClientRect().bottom, button.closest(".nav").getBoundingClientRect().bottom);
      if (sky >= innerHeight) return;
      const rect = footer.getBoundingClientRect();
      const scene = footer.cloneNode(false);
      for (const layer of footer.children) scene.append(layer.cloneNode(false));
      scene.inert = true;
      scene.classList.add("cena-anterior");
      scene.dataset.theme = root.dataset.theme;
      scene.style.top = `${rect.top}px`;
      scene.style.height = `${rect.height}px`;
      scene.style.setProperty("--centro", `${x}px ${y - rect.top}px`);
      scene.style.clipPath = `inset(${sky - rect.top}px 0 0)`;
      document.body.append(scene);
      const start = footer.getAnimations({ subtree: true }).find(a => a.animationName === "inspirar")?.startTime;
      if (start != null) for (const a of scene.getAnimations({ subtree: true })) a.startTime = start;
      return scene;
    }
    button?.addEventListener("click", () => {
      if (!document.startViewTransition || matchMedia("(prefers-reduced-motion: reduce)").matches) return toggle();
      const r = button.getBoundingClientRect();
      const x = r.left + r.width / 2, y = r.top + r.height / 2;
      const radius = Math.hypot(Math.max(x, innerWidth - x), Math.max(y, innerHeight - y));
      root.classList.add("onda");
      button.style.viewTransitionName = "tema";
      let scene;
      const transition = last = document.startViewTransition(() => {
        scene = liveScene(x, y);
        toggle();
      });
      transition.ready.then(() => {
        const timing = { duration: 650, easing: "cubic-bezier(.4,0,.2,1)" };
        // No celular a captura inclui a área sob as barras do navegador; o centro vem da posição do botão nela.
        const frame = name => root.getAnimations({ subtree: true }).find(a => a.effect?.pseudoElement === `::view-transition-group(${name})`)?.effect.getKeyframes()[0];
        const page = frame("root"), spot = frame("tema")?.transform?.match(/matrix\((.+)\)/)?.[1].split(",").map(parseFloat);
        let cx = x, cy = y, edge = radius;
        if (page && spot) {
          cx = spot[4] + r.width / 2; cy = spot[5] + r.height / 2;
          const w = parseFloat(page.width), h = parseFloat(page.height);
          edge = Math.hypot(Math.max(cx, w - cx), Math.max(cy, h - cy));
        }
        root.animate(
          { clipPath: [`circle(0 at ${cx}px ${cy}px)`, `circle(${edge}px at ${cx}px ${cy}px)`] },
          { ...timing, pseudoElement: "::view-transition-new(root)" }
        );
        scene?.animate({ "--raio": ["0px", `${radius}px`] }, { ...timing, fill: "forwards" });
      }).catch(() => {});
      // num clique rápido a onda anterior é cortada; só a última devolve as transições
      transition.finished.finally(() => {
        scene?.remove();
        if (last === transition) { root.classList.remove("onda"); button.style.viewTransitionName = ""; }
      });
    });
  });
  addEventListener("storage", e => {
    if (e.key === "foca.theme") { choice = e.newValue; apply(); }
  });
})();
