// Seletor de idioma: grava o cookie lang (o servidor lê em functions/_middleware.js) e abre a mesma página no idioma escolhido.
const PREFIXO = /^\/(pt-br|es|fr|zh)(?=\/|$)/;
const atual = location.pathname.match(PREFIXO)?.[1] ?? "en";
const caminho = location.pathname.replace(PREFIXO, "") || "/";
const destino = (l) => (l === "en" ? "" : `/${l}`) + caminho + location.search + location.hash;
const lembrar = (l) => { document.cookie = `lang=${l}; max-age=31536000; path=/; samesite=lax`; };

document.querySelectorAll("a[data-lang]").forEach((a) => {
  a.href = destino(a.dataset.lang);
  // O filtro do roadmap e o índice de versões mudam a âncora sem recarregar a página.
  a.addEventListener("click", () => { lembrar(a.dataset.lang); a.href = destino(a.dataset.lang); });
});
const seletor = document.querySelector("select.idioma");
if (seletor) {
  seletor.value = atual;
  seletor.parentElement.querySelector("span").textContent = atual.split("-")[0].toUpperCase();
  seletor.addEventListener("change", () => { lembrar(seletor.value); location.href = destino(seletor.value); });
}

// O Chrome dá :focus-visible ao <select> até no clique; o contorno fica só para quem chega pelo teclado.
for (const s of document.querySelectorAll(".lingua select, .versoes select")) {
  const pai = s.parentElement;
  s.addEventListener("pointerdown", () => pai.classList.add("clicado"));
  s.addEventListener("keydown", () => pai.classList.remove("clicado"));
  s.addEventListener("blur", () => pai.classList.remove("clicado"));
}
