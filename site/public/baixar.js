// #pergunta numa pergunta fechada (um link de fora): abre a pergunta ao chegar nela
const abrirPergunta = () => { const alvo = document.getElementById(decodeURIComponent(location.hash.slice(1))); if (alvo?.tagName === "DETAILS") alvo.open = true; };
addEventListener("hashchange", abrirPergunta);
abrirPergunta();

// Copiar dos comandos: o ícone vira ✓ e o rótulo vira "Copiado" (traduzido no data-ok) por um instante.
for (const b of document.querySelectorAll(".copiar")) b.addEventListener("click", async () => {
  b.dataset.rotulo ??= b.title;
  try { await navigator.clipboard.writeText(b.parentElement.querySelector("code").textContent); } catch { return; }
  b.classList.add("copiado"); b.title = b.dataset.ok; b.setAttribute("aria-label", b.dataset.ok);
  clearTimeout(b.volta);
  b.volta = setTimeout(() => { b.classList.remove("copiado"); b.title = b.dataset.rotulo; b.setAttribute("aria-label", b.dataset.rotulo); }, 1600);
});
