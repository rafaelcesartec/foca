// Idiomas: o HTML em inglês de public/ é a fonte; aqui o texto é trocado pelo de i18n/<idioma>.json (data-i18n, data-i18n-attr).
// Só roda nas páginas e nos vídeos (run_worker_first no wrangler.toml); os outros arquivos soltos saem direto de public/.
import en from "../i18n/en.json";
import ptBr from "../i18n/pt-br.json";
import es from "../i18n/es.json";
import fr from "../i18n/fr.json";
import zh from "../i18n/zh.json";
import { HTML_LANG, SITE, canonico, escolher, ehPagina, hreflangs, montar, prefixar, separar } from "./idioma.js";
import { faixa } from "./faixa.js";

const TEXTOS = { en, "pt-br": ptBr, es, fr, zh };
const VARY = "Accept-Language, Cookie";

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname.startsWith("/video/")) return comFaixa(request, await env.ASSETS.fetch(request));
    return pagina(request, env, url);
  },
};

async function pagina(request, env, url) {
  const next = () => env.ASSETS.fetch(request);
  const { idioma, caminho } = separar(url.pathname);
  // HEAD também: robô e leitor de link perguntam com HEAD antes de ler, e a página traduzida não existe como arquivo.
  if (!["GET", "HEAD"].includes(request.method) || !ehPagina(caminho)) return next();

  if (caminho === "/download" || caminho === "/download/") {
    return redirecionar(montar("/", idioma ?? "en") + url.search + "#baixar", 308);
  }
  // As novidades viraram a aba Lançados do roadmap; sem # no destino, o navegador leva junto o #v… de quem pediu uma versão.
  if (caminho === "/changelog" || caminho === "/changelog/") {
    return redirecionar(montar("/roadmap/", idioma ?? "en") + "?lancados", 308);
  }

  if (idioma) {
    if (!url.pathname.endsWith("/")) return redirecionar(`${url.pathname}/${url.search}`, 308);
    const original = await env.ASSETS.fetch(new Request(new URL(caminho, url)));
    if (!original.ok || !original.headers.get("content-type")?.includes("text/html")) return original;
    return comVary(comEstrelas(traduzir(original, idioma, caminho), idioma, estrelas()));
  }

  const destino = escolher(request.headers.get("accept-language") ?? "", request.headers.get("cookie") ?? "");
  const resposta = await next();
  if (destino !== "en" && resposta.status < 400) return redirecionar(montar(caminho, destino) + url.search, 302);
  if (!resposta.ok || !resposta.headers.get("content-type")?.includes("text/html")) return resposta;
  const comHreflang = new HTMLRewriter().on("head", { element: (e) => e.append(canonico(caminho, "en") + hreflangs(caminho), { html: true }) }).transform(resposta);
  return comVary(comEstrelas(comHreflang, "en", estrelas()));
}

// As estrelas do repositório, ao lado do ícone do GitHub no topo. Quem pergunta é o servidor, não o navegador de quem visita;
// a Cloudflare guarda a resposta por uma hora (um erro, como o limite da API, só por um minuto). Sem resposta (ou com zero
// estrelas), o ícone fica sozinho.
async function estrelas() {
  try {
    const r = await fetch("https://api.github.com/repos/rafaelcesartec/foca", {
      headers: { "User-Agent": "foca-site", Accept: "application/vnd.github+json" },
      cf: { cacheTtlByStatus: { "200-299": 3600, "300-599": 60 }, cacheEverything: true },
      signal: AbortSignal.timeout(800),
    });
    return r.ok ? (await r.json()).stargazers_count || null : null;
  } catch {
    return null;
  }
}

// recebe a promessa: o <head> (CSS, fontes) já segue para o navegador enquanto o GitHub responde; só o topo espera
function comEstrelas(resposta, idioma, pedido) {
  return new HTMLRewriter()
    .on(".github .estrelas", { async element(e) { if (await pedido) e.removeAttribute("hidden"); } })
    .on(".github .n", {
      async element(e) {
        const n = await pedido;
        if (n) e.setInnerContent(new Intl.NumberFormat(HTML_LANG[idioma], { notation: "compact", maximumFractionDigits: 1 }).format(n));
      },
    })
    .transform(resposta);
}

const doIdioma = (idioma) => (chave) => TEXTOS[idioma][chave] ?? en[chave]; // chave que falta cai no inglês

function traduzir(resposta, idioma, caminho) {
  const texto = doIdioma(idioma);
  const links = (html) => html.replace(/href="([^"]*)"/g, (_, h) => `href="${prefixar(h, idioma)}"`);
  return new HTMLRewriter()
    .on("html", { element: (e) => e.setAttribute("lang", HTML_LANG[idioma]) })
    .on("head", { element: (e) => e.append(canonico(caminho, idioma) + hreflangs(caminho), { html: true }) })
    .on('meta[property="og:url"]', { element: (e) => e.setAttribute("content", SITE + montar(caminho, idioma)) })
    .on("[data-i18n]", { element: (e) => e.setInnerContent(links(texto(e.getAttribute("data-i18n"))), { html: true }) })
    .on("[data-i18n-attr]", {
      element(e) {
        for (const par of e.getAttribute("data-i18n-attr").split(",")) {
          const [atributo, chave] = par.split(":");
          e.setAttribute(atributo, texto(chave));
        }
      },
    })
    .on("a[href]:not([data-lang])", { element: (e) => e.setAttribute("href", prefixar(e.getAttribute("href"), idioma)) })
    .transform(resposta);
}

function comVary(resposta) {
  const r = new Response(resposta.body, resposta);
  r.headers.set("Vary", VARY);
  // os mesmos cabeçalhos gerais de public/_headers, que não vale para resposta gerada pelo Worker
  r.headers.set("X-Content-Type-Options", "nosniff");
  r.headers.set("Referrer-Policy", "strict-origin-when-cross-origin");
  r.headers.set("Strict-Transport-Security", "max-age=31536000");
  r.headers.set("X-Frame-Options", "SAMEORIGIN");
  r.headers.delete("ETag"); // o corpo mudou, então o ETag do arquivo original não vale mais
  return r;
}

function redirecionar(para, status) {
  return new Response(null, { status, headers: { Location: para, Vary: VARY } });
}

// O Safari só toca vídeo de servidor que responde 206 a um pedido com Range, e os arquivos do Worker respondem 200 com o
// arquivo inteiro. Os vídeos têm poucos MB, então cortar o arquivo já lido aqui custa pouco.
async function comFaixa(request, resposta) {
  const pedido = request.headers.get("range");
  if (request.method !== "GET" || !pedido || resposta.status !== 200) return comBytes(resposta);
  const corpo = await resposta.arrayBuffer();
  const total = corpo.byteLength;
  const parte = faixa(pedido, total);
  if (!parte) return comBytes(new Response(corpo, resposta));
  if (parte.invalida) return new Response(null, { status: 416, headers: { "Content-Range": `bytes */${total}` } });
  const r = new Response(corpo.slice(parte.inicio, parte.fim + 1), { status: 206, headers: resposta.headers });
  r.headers.set("Content-Range", `bytes ${parte.inicio}-${parte.fim}/${total}`);
  r.headers.set("Accept-Ranges", "bytes");
  r.headers.delete("Content-Length"); // o runtime põe o do pedaço
  return r;
}

function comBytes(resposta) {
  const r = new Response(resposta.body, resposta);
  r.headers.set("Accept-Ranges", "bytes");
  return r;
}
