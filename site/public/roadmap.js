const filters = [...document.querySelectorAll(".atalhos a")];
const board = document.querySelector(".quadro");
const releases = [...document.querySelectorAll(".versao:not([hidden])")];
const latest = document.querySelector("[data-latest]");
if (releases.length) {
  latest.href = "#" + releases[0].id;
  latest.append(" " + releases[0].id);
  latest.hidden = false;
}
// Sem JavaScript as notas continuam abertas. O make promote precisa da section original.
for (const release of releases) {
  const details = document.createElement("details");
  const summary = document.createElement("summary");
  const content = release.querySelector(".corpo");
  summary.append(release.querySelector(".quem"), content.querySelector("h2"));
  details.append(summary, content);
  release.append(details);
}
const sections = [...board.querySelectorAll(".coluna")];
// /changelog/ redireciona para cá com ?lancados e sem #, para o navegador não perder o #v… de quem pediu uma versão.
if (new URLSearchParams(location.search).has("lancados")) history.replaceState(null, "", location.pathname + (location.hash || "#shipped"));

function filter() {
  const tab = filters.find(a => a.hash === location.hash);
  // um #v… é uma versão: abre a aba em que ela está e rola até ela
  const target = !tab && location.hash ? releases.find(r => "#" + r.id === location.hash) : null;
  const selected = tab ?? filters.find(a => a.hash === "#" + target?.closest(".coluna")?.id) ?? filters[0];
  for (const a of filters) {
    if (a === selected) a.setAttribute("aria-current", "location");
    else a.removeAttribute("aria-current");
  }
  const all = selected.hash === "#all";
  board.classList.toggle("filtrado", !all);
  for (const section of sections) section.hidden = !all && selected.hash !== "#" + section.id;
  const current = target ?? (selected.hash === "#shipped" ? releases[0] : null);
  if (current) current.querySelector("details").open = true;
  if (target) (target === releases[0] ? board : target).scrollIntoView();
}

for (const a of filters) {
  const count = document.createElement("span");
  count.className = "total";
  // a versão de teste fica escondida até o make promote e não entra na conta
  count.textContent = document.getElementById(a.hash.slice(1)).querySelectorAll(".item, .versao:not([hidden])").length;
  a.append(count);
  a.addEventListener("click", e => {
    if (e.ctrlKey || e.metaKey || e.altKey || e.shiftKey) return;
    e.preventDefault();
    if (location.hash !== a.hash) history.pushState(null, "", a.hash);
    filter();
    if (board.getBoundingClientRect().top < filters[0].parentElement.getBoundingClientRect().bottom) board.scrollIntoView();
  });
}
filter();
addEventListener("hashchange", filter);

const jump = document.querySelector(".versoes select");

if (releases.length) {
  jump.add(new Option(jump.getAttribute("aria-label"), ""));
  for (const release of releases) jump.add(new Option(release.id, release.id));
  jump.parentElement.hidden = false;
  jump.addEventListener("change", () => {
    if (jump.value && location.hash === "#" + jump.value) filter();
    else if (jump.value) location.hash = jump.value;
    jump.value = "";
  });
}
