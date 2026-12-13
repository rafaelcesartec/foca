const search = document.querySelector(".busca input");
const tools = [...document.querySelectorAll(".ferramenta")];
const matches = document.querySelector(".matches");
const normalize = s => s.toLowerCase().normalize("NFD").replace(/\p{M}/gu, "");
const entries = [...document.querySelectorAll(".recurso")].map(el => [el, normalize(el.querySelector("summary").textContent + " " + el.id)]);

function findFeatures() {
  const words = normalize(search.value.trim()).split(/\s+/);
  let count = 0;
  for (const [el, text] of entries) {
    el.hidden = !words.every(word => text.includes(word));
    if (!el.hidden) count++;
  }
  for (const tool of tools) {
    tool.hidden = !tool.querySelector(".recurso:not([hidden])");
    let visible = false;
    for (const child of [...tool.children].reverse()) {
      if (child.matches(".recurso") && !child.hidden) visible = true;
      if (child.matches(".subgrupo")) {
        child.hidden = !visible;
        visible = false;
      }
    }
  }
  matches.hidden = !words[0] || !count;
  matches.querySelector("strong").textContent = count;
  document.querySelector(".empty").hidden = count > 0;
  document.querySelector(".recursos").classList.toggle("buscando", !!words[0]);
}

function reveal() {
  const target = document.getElementById(location.hash.slice(1));
  if (!target?.matches(".recurso,.subgrupo,.ferramenta")) return;
  if (search.value) { search.value = ""; findFeatures(); }
  if (target.matches(".recurso")) target.open = true;
  target.scrollIntoView();
}

search.parentElement.hidden = false;
search.addEventListener("input", findFeatures);
document.querySelector(".indice").addEventListener("click", () => {
  search.value = "";
  findFeatures();
});
addEventListener("hashchange", reveal);
reveal();
