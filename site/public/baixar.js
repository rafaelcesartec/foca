// #pergunta numa pergunta fechada (um link de fora): abre a pergunta ao chegar nela
const abrirPergunta = () => { const alvo = document.getElementById(decodeURIComponent(location.hash.slice(1))); if (alvo?.tagName === "DETAILS") alvo.open = true; };
addEventListener("hashchange", abrirPergunta);
abrirPergunta();
