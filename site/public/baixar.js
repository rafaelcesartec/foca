// Ao baixar o DMG, um aviso curto lembra o passo do "Abrir Mesmo Assim" (o app não é notarizado): é ali que muita gente desiste.
const aviso = document.querySelector(".aviso-baixar");
if (aviso) {
  document.addEventListener("click", (e) => { if (e.target.closest('a[href$=".dmg"]')) aviso.hidden = false; });
  aviso.querySelector(".fechar").addEventListener("click", () => { aviso.hidden = true; });
  aviso.querySelector("a").addEventListener("click", () => { aviso.hidden = true; });
}
// #abrir numa pergunta fechada (o link do topo, o do aviso): abre a pergunta ao chegar nela
const abrirPergunta = () => { const alvo = document.getElementById(decodeURIComponent(location.hash.slice(1))); if (alvo?.tagName === "DETAILS") alvo.open = true; };
addEventListener("hashchange", abrirPergunta);
abrirPergunta();
