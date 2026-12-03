// Celular e tablet (até 1020 px): os links do topo ficam num painel aberto pelo botão ☰. O painel copia os links do <nav> desta
// página, já traduzidos, para a lista não se repetir em cada HTML. Sem script, o CSS deixa o <nav> à mostra.
const celular = document.querySelector(".menu-celular");
const links = document.querySelector(".nav nav");
if (celular && links) {
  const folha = document.createElement("div");
  folha.className = "folha";
  folha.id = "menu-celular";
  folha.hidden = true;
  for (const a of links.querySelectorAll(":scope > a")) folha.append(a.cloneNode(true));
  celular.closest(".nav").append(folha);
  const abrir = (sim) => { celular.setAttribute("aria-expanded", sim); folha.hidden = !sim; if (sim) folha.querySelector("a")?.focus(); };
  celular.addEventListener("click", () => abrir(folha.hidden));
  folha.addEventListener("click", (e) => { if (e.target.closest("a")) abrir(false); });
  document.addEventListener("click", (e) => { if (!folha.hidden && !folha.contains(e.target) && !celular.contains(e.target)) abrir(false); });
  document.addEventListener("keydown", (e) => { if (e.key === "Escape" && !folha.hidden) { abrir(false); celular.focus(); } });
  matchMedia("(min-width: 1021px)").addEventListener("change", (e) => { if (e.matches) abrir(false); });
}
