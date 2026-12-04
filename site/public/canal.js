// Página de download: o seletor Estável | Aurora mostra um canal só e troca o endereço (?channel=aurora) sem recarregar.
// Sem este script os dois canais ficam à mostra, um depois do outro.
const canais = document.querySelector(".canais"); // nome único: os scripts da página dividem o mesmo escopo global
if (canais) {
  let noite;
  const mostrar = (canal, clique) => {
    for (const a of canais.querySelectorAll("a")) a.dataset.canal === canal ? a.setAttribute("aria-current", "true") : a.removeAttribute("aria-current");
    for (const s of document.querySelectorAll(".canal")) s.hidden = s.id !== canal;
    document.querySelector(".baixar").dataset.canal = canal; // a página troca o fundo e as cores pelo canal (ver o <style> dela)
    // a Aurora é a noite: a página toda (topo, menu, convite) vai para o tom escuro; o Foca fica na superfície, claro
    const tom = () => {
      document.body.dataset.depth = canal === "aurora" ? "night" : "surface";
      document.querySelector('meta[name="theme-color"]').content = canal === "aurora" ? "#0F1B3F" : "#DCE8EF";
    };
    // a volta clareia o menu no começo; a ida, que é a volta de trás para frente, escurece no fim
    clearTimeout(noite);
    if (clique && canal === "aurora" && !matchMedia("(prefers-reduced-motion: reduce)").matches) noite = setTimeout(tom, 600);
    else tom();
  };
  mostrar(new URLSearchParams(location.search).get("channel") === "aurora" ? "aurora" : "estavel");
  canais.hidden = false;
  canais.addEventListener("click", (e) => {
    const a = e.target.closest("a");
    if (!a) return;
    e.preventDefault();
    mostrar(a.dataset.canal, true);
    history.replaceState(null, "", a.href);
  });
}

// A data de cada versão vem da API pública do GitHub; se ela falhar ou a Release não existir, a linha fica escondida.
const dia = new Intl.DateTimeFormat(document.documentElement.lang, { dateStyle: "long" });
for (const linha of document.querySelectorAll("[data-release]")) {
  fetch(`https://api.github.com/repos/rafaelcesartec/foca/releases/${linha.dataset.release}`)
    .then((r) => (r.ok ? r.json() : Promise.reject()))
    .then((r) => {
      // a Aurora reaproveita a mesma Release a cada mudança: a data que vale é a do arquivo
      const quando = linha.dataset.asset ? r.assets.find((a) => a.name === linha.dataset.asset)?.updated_at : r.published_at;
      if (!quando) return;
      linha.textContent = linha.textContent.replace("{v}", r.tag_name.replace(/^v/, "")).replace("{data}", dia.format(new Date(quando)));
      linha.hidden = false;
    })
    .catch(() => {});
}
