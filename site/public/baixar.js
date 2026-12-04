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

// O botão baixa o dmg com a versão no nome (foca-0.4.2.dmg, foca-aurora-0.4.2-378.dmg). Sem resposta da API do GitHub, ou numa
// versão sem esse arquivo, fica o endereço fixo (Foca.dmg, FocaAurora.dmg), que baixa a mesma coisa.
for (const [fixo, release, nome] of [
  ["/releases/latest/download/Foca.dmg", "latest", /^foca-\d+\.\d+\.\d+\.dmg$/],
  ["/releases/download/aurora-latest/FocaAurora.dmg", "tags/aurora-latest", /^foca-aurora-\d+\.\d+\.\d+-\d+\.dmg$/],
]) {
  const botoes = document.querySelectorAll(`a[href$="${fixo}"]`);
  if (!botoes.length) continue;
  fetch(`https://api.github.com/repos/rafaelcesartec/foca/releases/${release}`)
    .then((r) => (r.ok ? r.json() : Promise.reject()))
    .then((r) => {
      const dmg = r.assets.find((a) => nome.test(a.name));
      if (dmg) for (const a of botoes) a.href = dmg.browser_download_url;
    })
    .catch(() => {});
}
