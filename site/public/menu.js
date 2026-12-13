const header = document.querySelector(".nav");
const menu = header.querySelector(".menu-celular");
const nav = header.querySelector("nav");
nav.id = menu.getAttribute("aria-controls");
const setOpen = open => {
  menu.setAttribute("aria-expanded", String(open));
  nav.classList.toggle("aberto", open);
  if (open) nav.querySelector("a").focus();
};
menu.addEventListener("click", () => setOpen(!nav.classList.contains("aberto")));
document.addEventListener("click", e => { if (!menu.contains(e.target)) setOpen(false); });
document.addEventListener("focusin", e => { if (!header.contains(e.target)) setOpen(false); });
document.addEventListener("keydown", e => {
  if (e.key === "Escape" && nav.classList.contains("aberto")) { setOpen(false); menu.focus(); }
});
matchMedia("(min-width: 1021px)").addEventListener("change", () => setOpen(false));
const scrolled = () => header.classList.toggle("rolou", scrollY > 24);
scrolled();
addEventListener("scroll", scrolled, { passive: true });
