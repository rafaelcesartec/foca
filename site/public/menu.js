// Menu "Features": um botão com aria-expanded abre o painel; Esc, clique fora e sair com Tab fecham.
// Sem este script (ou em tela estreita) o CSS mostra no lugar o link simples para /features/.
const menu = document.querySelector(".menu");
if (menu) {
  const botao = menu.querySelector(".menu-btn");
  const painel = menu.querySelector(".menu-panel");
  const abrir = (sim) => { botao.setAttribute("aria-expanded", sim); painel.hidden = !sim; };
  botao.addEventListener("click", () => abrir(painel.hidden));
  painel.addEventListener("click", (e) => { if (e.target.closest("a")) abrir(false); }); // âncora na mesma página não recarrega
  document.addEventListener("click", (e) => { if (!menu.contains(e.target)) abrir(false); });
  menu.addEventListener("focusout", (e) => { if (!menu.contains(e.relatedTarget)) abrir(false); });
  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape" && !painel.hidden) { abrir(false); botao.focus(); }
  });
}

// Celular e tablet (até 1020 px): os links do topo ficam num painel aberto pelo botão ☰. O painel copia os links do <nav> desta
// página, já traduzidos, para a lista não se repetir em cada HTML. Sem script, o CSS deixa o <nav> à mostra.
const celular = document.querySelector(".menu-celular");
const links = document.querySelector(".nav nav");
if (celular && links) {
  const folha = document.createElement("div");
  folha.className = "folha";
  folha.id = "menu-celular";
  folha.hidden = true;
  for (const a of links.querySelectorAll(":scope > a, .menu-link")) {
    const copia = a.cloneNode(true);
    copia.removeAttribute("class");
    folha.append(copia);
  }
  celular.closest(".nav").append(folha);
  const abrir = (sim) => { celular.setAttribute("aria-expanded", sim); folha.hidden = !sim; if (sim) folha.querySelector("a")?.focus(); };
  celular.addEventListener("click", () => abrir(folha.hidden));
  folha.addEventListener("click", (e) => { if (e.target.closest("a")) abrir(false); });
  document.addEventListener("click", (e) => { if (!folha.hidden && !folha.contains(e.target) && !celular.contains(e.target)) abrir(false); });
  document.addEventListener("keydown", (e) => { if (e.key === "Escape" && !folha.hidden) { abrir(false); celular.focus(); } });
  matchMedia("(min-width: 1021px)").addEventListener("change", (e) => { if (e.matches) abrir(false); });
}
