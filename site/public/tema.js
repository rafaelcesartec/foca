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
    document.querySelector(".tema")?.addEventListener("click", () => {
      choice = root.dataset.theme === "dark" ? "light" : "dark";
      try { localStorage.setItem("foca.theme", choice); } catch {}
      apply();
    });
  });
  addEventListener("storage", e => {
    if (e.key === "foca.theme") { choice = e.newValue; apply(); }
  });
})();
