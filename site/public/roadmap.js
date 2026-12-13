const filters = [...document.querySelectorAll(".atalhos a")];
const board = document.querySelector(".quadro");
const sections = [...board.querySelectorAll(".coluna")];

function filter() {
  const selected = filters.find(a => a.hash === location.hash) ?? filters[0];
  for (const a of filters) {
    if (a === selected) a.setAttribute("aria-current", "location");
    else a.removeAttribute("aria-current");
  }
  const all = selected.hash === "#all";
  board.classList.toggle("filtrado", !all);
  for (const section of sections) section.hidden = !all && selected.hash !== "#" + section.id;
}

for (const a of filters) {
  const count = document.createElement("span");
  count.className = "total";
  count.textContent = document.getElementById(a.hash.slice(1)).querySelectorAll(".item").length;
  a.append(count);
  a.addEventListener("click", e => {
    if (e.ctrlKey || e.metaKey || e.altKey || e.shiftKey) return;
    e.preventDefault();
    if (location.hash !== a.hash) history.pushState(null, "", a.hash);
    filter();
  });
}
for (const link of board.querySelectorAll("[data-v]")) {
  link.textContent = link.textContent.replace("{v}", link.dataset.v);
  link.hidden = false;
}
filter();
addEventListener("hashchange", filter);
