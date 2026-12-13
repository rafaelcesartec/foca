// Carrega logo depois do <header>, sem defer, para o topo já sair medido na primeira pintura.
const header = document.querySelector(".nav");
const wrap = header.querySelector(".wrap");
const menu = header.querySelector(".menu-celular");
const nav = header.querySelector("nav");
nav.id = menu.getAttribute("aria-controls");
const setOpen = open => {
  menu.setAttribute("aria-expanded", String(open));
  nav.classList.toggle("aberto", open);
  if (open) nav.querySelector("a").focus();
};
menu.addEventListener("click", () => setOpen(!nav.classList.contains("aberto")));
document.addEventListener("click", e => { if (!menu.contains(e.target)) setOpen(false); });
document.addEventListener("focusin", e => { if (!header.contains(e.target)) setOpen(false); });
document.addEventListener("keydown", e => {
  if (e.key === "Escape" && nav.classList.contains("aberto")) { setOpen(false); menu.focus(); }
});

// O topo esconde uma coisa por vez, na ordem abaixo, só quando o que está à mostra não cabe com folga.
const ETAPAS = ["menu", "sem-seta", "sem-baixar", "sem-github", "sem-globo"];
const FOLGA = 32;
const cabe = () => {
  // o menu aberto é uma folha flutuante e não ocupa lugar na linha
  const itens = [...wrap.children].filter(e => e.offsetWidth && !(e === nav && header.classList.contains("menu")));
  const gap = parseFloat(getComputedStyle(wrap).columnGap) || 0;
  const largura = itens.reduce((soma, e) => soma + e.offsetWidth, 0) + gap * (itens.length - 1);
  return largura + FOLGA <= wrap.clientWidth;
};
const ajustar = () => {
  header.classList.remove(...ETAPAS);
  for (const etapa of ETAPAS) {
    if (cabe()) break;
    header.classList.add(etapa);
  }
  if (!header.classList.contains("menu")) setOpen(false);
};
ajustar();
new ResizeObserver(ajustar).observe(wrap);
document.fonts?.ready.then(ajustar);
addEventListener("load", ajustar);

const scrolled = () => header.classList.toggle("rolou", scrollY > 24);
scrolled();
addEventListener("scroll", scrolled, { passive: true });
