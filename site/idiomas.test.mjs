// Roda com: node site/idiomas.test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { IDIOMAS, canonico, doCabecalho, doCookie, escolher, separar, montar, ehPagina, prefixar, hreflangs } from "./worker/idioma.js";
import { faixa } from "./worker/faixa.js";

// idioma: cookie ganha do cabeçalho; o preferido por q que o site tem; nada serve = inglês
assert.equal(doCabecalho("pt-BR,pt;q=0.9,en;q=0.8"), "pt-br");
assert.equal(doCabecalho("en-US,en;q=0.9,pt;q=0.8"), "en");
assert.equal(doCabecalho("de;q=1, fr;q=0.8, en;q=0.5"), "fr");
assert.equal(doCabecalho("en;q=0.5, es;q=0.9"), "es");
assert.equal(doCabecalho("zh-TW"), "zh");
assert.equal(doCabecalho("pt;q=0"), "en");
assert.equal(doCabecalho("de, ja"), "en");
assert.equal(doCabecalho(""), "en");
assert.equal(doCookie("a=1; lang=fr; b=2"), "fr");
assert.equal(doCookie("lang=xx"), null);
assert.equal(doCookie("xlang=fr"), null);
assert.equal(escolher("pt-BR", "lang=en"), "en");
assert.equal(escolher("pt-BR", "lang=zh"), "zh");
assert.equal(escolher("pt-BR", "lang=xx"), "pt-br");
assert.equal(escolher("en", ""), "en");

// caminhos
assert.deepEqual(separar("/pt-br/features/"), { idioma: "pt-br", caminho: "/features/" });
assert.deepEqual(separar("/zh"), { idioma: "zh", caminho: "/" });
assert.deepEqual(separar("/zh/"), { idioma: "zh", caminho: "/" });
assert.deepEqual(separar("/pt-brasil/"), { idioma: null, caminho: "/pt-brasil/" });
assert.deepEqual(separar("/features/"), { idioma: null, caminho: "/features/" });
assert.equal(montar("/", "fr"), "/fr/");
assert.equal(montar("/privacy/", "es"), "/es/privacy/");
assert.equal(montar("/privacy/", "en"), "/privacy/");
assert.ok(ehPagina("/") && ehPagina("/download/") && ehPagina("/download"));
for (const p of ["/img/frente.jpg", "/pagina.css", "/icone.svg", "/og.jpg", "/seletor.js", "/menu.js", "/recursos.svg"]) assert.ok(!ehPagina(p), p);
assert.ok(ehPagina("/features/") && ehPagina("/changelog/") && ehPagina("/changelog"));
assert.equal(prefixar("/features/", "pt-br"), "/pt-br/features/");
assert.equal(prefixar("/#como", "es"), "/es/#como");
assert.equal(prefixar("/", "fr"), "/fr/");
assert.equal(prefixar("/?lista=ok#lista", "zh"), "/zh/?lista=ok#lista");
for (const h of ["#lista", "mailto:a@b.com", "https://rafaelcesar.com", "//cdn.x/a", "/icone.svg", "/img/ceu.jpg", "https://github.com/rafaelcesartec/foca"]) assert.equal(prefixar(h, "pt-br"), h, h);
assert.equal(prefixar("/features/", "en"), "/features/");
assert.equal(hreflangs("/features/").match(/hreflang/g).length, 6);
assert.match(hreflangs("/features/"), /hreflang="zh-Hans" href="https:\/\/foca\.rafaelcesar\.com\/zh\/features\/"/);
assert.match(hreflangs("/features/"), /hreflang="x-default" href="https:\/\/foca\.rafaelcesar\.com\/features\/"/);
assert.match(canonico("/download/", "pt-br"), /rel="canonical" href="https:\/\/foca\.rafaelcesar\.com\/pt-br\/download\/"/);
assert.match(canonico("/", "en"), /rel="canonical" href="https:\/\/foca\.rafaelcesar\.com\/"/);
assert.match(canonico("/", "zh"), /og:locale" content="zh_CN"/);

// traduções: mesmas chaves do inglês, mesmas marcas HTML, e toda chave usada nas páginas existe
const json = (l) => JSON.parse(readFileSync(new URL(`./i18n/${l}.json`, import.meta.url), "utf8"));
const en = json("en");
const marcas = (t) => t.match(/<[^>]+>|\{(?:v|data)\}/g) ?? [];
for (const l of IDIOMAS.slice(1)) {
  const tr = json(l);
  assert.deepEqual(Object.keys(tr).sort(), Object.keys(en).sort(), `${l}: chaves diferentes do en.json`);
  for (const [k, v] of Object.entries(tr)) {
    assert.deepEqual(marcas(v), marcas(en[k]), `${l}: marcas HTML diferentes em ${k}`);
    if (en[k] !== "") assert.ok(v.trim() !== "", `${l}: ${k} vazio`);
  }
}
const paginas = ["index.html", "features/index.html", "privacy/index.html", "donate/index.html", "roadmap/index.html"];
const usadas = new Set();
for (const p of paginas) {
  const html = readFileSync(new URL(`./public/${p}`, import.meta.url), "utf8");
  for (const m of html.matchAll(/data-i18n="([^"]+)"/g)) usadas.add(m[1]);
  for (const m of html.matchAll(/data-i18n-attr="([^"]+)"/g)) for (const par of m[1].split(",")) usadas.add(par.split(":")[1]);
}
for (const k of usadas) assert.ok(k in en, `chave usada e ausente do en.json: ${k}`);
for (const k of Object.keys(en)) assert.ok(usadas.has(k), `chave do en.json que nenhuma página usa: ${k}`);

// A home tem de continuar instalável mesmo se o GitHub não responder à consulta de versão.
const pagina = (p) => readFileSync(new URL(`./public/${p}`, import.meta.url), "utf8");
const hero = pagina("index.html").match(/<section id="baixar"[\s\S]+?<\/section>/)[0];
assert.ok(hero.includes('href="https://github.com/rafaelcesartec/foca/releases/latest/download/Foca.dmg"'));
assert.ok(hero.includes("<code>brew install --cask rafaelcesartec/foca/foca</code>"));
assert.ok(hero.includes("<code>curl -fsSL https://foca.rafaelcesar.com/install.sh | bash</code>"));

// Cada filtro leva a uma seção, e as versões moram na aba Lançados, onde o make release e o make promote as procuram.
const roadmap = pagina("roadmap/index.html");
for (const [, id] of roadmap.matchAll(/href="#([^"]+)"/g)) assert.ok(roadmap.includes(`id="${id}"`), id);
const lancados = roadmap.slice(roadmap.indexOf('<section class="coluna" id="shipped"'));
assert.ok(/<section class="versao" id="v\d+\.\d+\.\d+">/.test(lancados), "nenhuma versão em Lançados");
assert.ok(readFileSync(new URL("../Makefile", import.meta.url), "utf8").includes("CHANGELOG = site/public/roadmap/index.html"));

// o mapa do site traz toda página nos 5 idiomas
const mapa = readFileSync(new URL("./public/sitemap.xml", import.meta.url), "utf8");
assert.ok(!mapa.includes("/download/"));
for (const l of IDIOMAS) assert.equal(prefixar("/#baixar", l), montar("/", l) + "#baixar");
for (const p of paginas) for (const l of IDIOMAS) {
  const url = `https://foca.rafaelcesar.com${l === "en" ? "" : `/${l}`}/${p.replace(/index\.html$/, "")}`;
  assert.ok(mapa.includes(`<loc>${url}</loc>`), `falta no sitemap.xml: ${url}`);
}

// o site é grátis e sem conta: nada aponta para o que saiu (preços, termos, reembolsos, admin, API, Paddle) e nenhuma chave de página que saiu sobra
const texto = [...paginas.map((p) => readFileSync(new URL(`./public/${p}`, import.meta.url), "utf8")), readFileSync(new URL("./public/sitemap.xml", import.meta.url), "utf8")].join("\n");
for (const p of ["/pricing/", "/terms/", "/refunds/", "/admin/", "/api/", "paddle", "checkout"]) assert.ok(!texto.includes(p), `sobrou ${p}`);
for (const l of IDIOMAS) for (const k of Object.keys(json(l))) assert.ok(!/^(pricing|terms|refunds)\./.test(k), `${l}: chave de página que saiu: ${k}`);

// vídeo por partes (worker/faixa.js): o Safari pede bytes=0-1 antes de tocar
assert.deepEqual(faixa("bytes=0-1", 1000), { inicio: 0, fim: 1 });
assert.deepEqual(faixa("bytes=500-", 1000), { inicio: 500, fim: 999 });
assert.deepEqual(faixa("bytes=900-5000", 1000), { inicio: 900, fim: 999 });
assert.deepEqual(faixa("bytes=-100", 1000), { inicio: 900, fim: 999 });
assert.deepEqual(faixa("bytes=-5000", 1000), { inicio: 0, fim: 999 });
assert.deepEqual(faixa("bytes=1000-", 1000), { invalida: true });
assert.deepEqual(faixa("bytes=5-2", 1000), { invalida: true });
assert.equal(faixa("bytes=0-1,5-9", 1000), null);
assert.equal(faixa("items=0-1", 1000), null);
assert.equal(faixa("bytes=-", 1000), null);

console.log(`idiomas: ok (${Object.keys(en).length} chaves)`);
