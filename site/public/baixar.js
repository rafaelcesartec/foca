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

// O botão baixa o dmg com a versão no nome (foca-0.4.2.dmg); a linha "Versão {v}" da página de download vem da mesma resposta.
// Sem resposta da API do GitHub, ou numa versão sem esse arquivo, fica o endereço fixo (Foca.dmg), que baixa a mesma coisa,
// e a linha continua escondida.
const botoes = document.querySelectorAll('a[href$="/releases/latest/download/Foca.dmg"]');
const linha = document.querySelector("[data-release]");
if (botoes.length) {
  fetch("https://api.github.com/repos/rafaelcesartec/foca/releases/latest")
    .then((r) => (r.ok ? r.json() : Promise.reject()))
    .then((r) => {
      const dmg = r.assets.find((a) => /^foca-\d+\.\d+\.\d+\.dmg$/.test(a.name));
      if (dmg) for (const a of botoes) a.href = dmg.browser_download_url;
      if (linha && r.published_at) {
        const dia = new Intl.DateTimeFormat(document.documentElement.lang, { dateStyle: "long" });
        linha.textContent = linha.textContent.replace("{v}", r.tag_name.replace(/^v/, "")).replace("{data}", dia.format(new Date(r.published_at)));
        linha.hidden = false;
      }
    })
    .catch(() => {});
}
