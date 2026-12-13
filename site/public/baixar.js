// Copiar dos comandos e do Pix: o ícone vira ✓ e o rótulo vira "Copiado" (traduzido no data-ok) por um instante.
for (const b of document.querySelectorAll(".copiar")) b.addEventListener("click", async () => {
  b.dataset.rotulo ??= b.title;
  // o do Pix leva o código no data-copia, porque o código não aparece na tela
  const code = b.parentElement.querySelector("code");
  const texto = b.dataset.copia ?? code.textContent;
  try { await navigator.clipboard.writeText(texto); } catch {
    if (code) window.getSelection()?.selectAllChildren(code);
    else prompt("", texto);
    return;
  }
  // o botão do Pix mostra o rótulo escrito (.escrito), que troca junto
  const rotulo = b.querySelector(".escrito");
  b.dataset.texto ??= rotulo?.textContent;
  const mostrar = (copiado) => {
    b.classList.toggle("copiado", copiado);
    if (rotulo) rotulo.textContent = copiado ? b.dataset.ok : b.dataset.texto;
    else { b.title = copiado ? b.dataset.ok : b.dataset.rotulo; b.setAttribute("aria-label", b.title); }
  };
  mostrar(true);
  clearTimeout(b.volta);
  b.volta = setTimeout(() => mostrar(false), 1600);
});

// O botão baixa o dmg com a versão no nome (foca-0.4.2.dmg); a linha "Versão {v}" da seção de download vem da mesma resposta.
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
