// O make promote remove o hidden. Até lá a versão de teste fica fora do índice.
const jump = document.querySelector(".versoes select");
const releases = document.querySelectorAll(".versao:not([hidden])");
if (releases.length) {
  jump.add(new Option(jump.getAttribute("aria-label"), ""));
  for (const release of releases) jump.add(new Option(release.id, release.id));
  jump.parentElement.hidden = false;
  jump.addEventListener("change", () => {
    if (jump.value) location.hash = jump.value;
    jump.value = "";
  });
}
