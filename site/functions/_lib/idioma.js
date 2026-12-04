// Idiomas do site: partes puras (sem Cloudflare) para o middleware e para o teste. Inglês fica na raiz; os outros em /<código>/.
export const IDIOMAS = ["en", "pt-br", "es", "fr", "zh"];
export const HTML_LANG = { en: "en", "pt-br": "pt-BR", es: "es", fr: "fr", zh: "zh-Hans" };
export const SITE = "https://foca.rafaelcesar.com";

const PREFIXO = new RegExp(`^/(${IDIOMAS.slice(1).join("|")})(/.*)?$`);
const PRIMARIO = { en: "en", pt: "pt-br", es: "es", fr: "fr", zh: "zh" };

export function doCookie(cookie = "") {
  const valor = /(?:^|;\s*)lang=([^;]*)/.exec(cookie)?.[1];
  return IDIOMAS.includes(valor) ? valor : null;
}

// "pt-BR,pt;q=0.9,en;q=0.8" -> "pt-br": o primeiro por q que o site tem; nenhum serve = en
export function doCabecalho(accept = "") {
  const itens = accept.split(",").map((parte, i) => {
    const [tag, ...params] = parte.trim().toLowerCase().split(";");
    const q = params.find((p) => p.trim().startsWith("q="));
    return { tag, q: q ? Number(q.trim().slice(2)) : 1, i };
  }).filter((x) => x.tag && x.q > 0).sort((a, b) => b.q - a.q || a.i - b.i);
  for (const { tag } of itens) {
    const idioma = PRIMARIO[tag.split("-")[0]];
    if (idioma) return idioma;
  }
  return "en";
}

// o cookie (escolha da pessoa no seletor) ganha do navegador
export const escolher = (accept, cookie) => doCookie(cookie) ?? doCabecalho(accept);

// "/pt-br/features/" -> { idioma: "pt-br", caminho: "/features/" }; sem prefixo, idioma é null
export function separar(pathname) {
  const m = PREFIXO.exec(pathname);
  return m ? { idioma: m[1], caminho: m[2] ?? "/" } : { idioma: null, caminho: pathname };
}

export const montar = (caminho, idioma) => (idioma === "en" ? caminho : `/${idioma}${caminho}`);

// página = caminho sem extensão que não é das imagens
export const ehPagina = (caminho) => !/^\/img(\/|$)/.test(caminho) && !/\.[^/]*$/.test(caminho);

// link interno de página ganha o prefixo; arquivo, #âncora, mailto: e https: ficam como estão
export function prefixar(href, idioma) {
  if (idioma === "en" || !/^\/(?!\/)/.test(href)) return href;
  const [, caminho, resto] = /^([^?#]*)(.*)$/.exec(href);
  return ehPagina(caminho) ? montar(caminho, idioma) + resto : href;
}

// o endereço oficial da página (sem ?query), o nome do site e o idioma da prévia de link: o Google e as redes não juntam
// /download/?channel=aurora com /download/ nem confundem as traduções entre si
const OG_LOCALE = { en: "en_US", "pt-br": "pt_BR", es: "es_ES", fr: "fr_FR", zh: "zh_CN" };
export const canonico = (caminho, idioma) =>
  `<link rel="canonical" href="${SITE}${montar(caminho, idioma)}"><meta property="og:site_name" content="Foca"><meta property="og:locale" content="${OG_LOCALE[idioma]}">`;

export const hreflangs = (caminho) => [
  ...IDIOMAS.map((l) => `<link rel="alternate" hreflang="${HTML_LANG[l]}" href="${SITE}${montar(caminho, l)}">`),
  `<link rel="alternate" hreflang="x-default" href="${SITE}${caminho}">`,
].join("");
