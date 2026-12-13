// Monta a página de recursos a partir de docs/funcionalidades/<ferramenta>/: o miolo de public/features/index.html (entre as
// marcas) e as chaves features.t.* e features.f.* de i18n/pt-br.json. O inglês do HTML vem de i18n/en.json.
// Roda com: node site/recursos.mjs
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const raiz = new URL("../", import.meta.url);
const ler = (caminho) => readFileSync(new URL(caminho, raiz), "utf8");
export const PAGINA = "site/public/features/index.html";
export const PT_BR = "site/i18n/pt-br.json";
export const DOCS = "docs/funcionalidades/";
const COMECO = "<!-- recursos: começo. Gerado por site/recursos.mjs a partir de docs/funcionalidades; não edite à mão -->";
const FIM = "<!-- recursos: fim -->";

// o menu do topo de todas as páginas aponta para #record e #ai: essas ferramentas guardam a âncora antiga
const ANCORA = { gravador: "record", ia: "ai" };
// subgrupo (campo group) -> âncora do menu do topo; o título vem da chave features.g.<âncora>, que o menu já usa
export const SUBGRUPOS = { "Zoom e cursor": "zoom", "Teclas, legendas e voz": "keys", "Cortes e formato": "edit", "Visual e exportação": "look" };
const SECOES = { "A dor": "pain", "O que faz": "what", "Como funciona": "how", "Onde fica": "where" };
const STATUS = ["disponível", "próxima versão"];

// o que só existe na próxima versão sai: marcas em linhas próprias tiram as linhas, dentro da frase tiram só o trecho
export const corta = (texto) => texto
  .replace(/^<!-- próxima versão -->\n[\s\S]*?\n<!-- \/próxima versão -->\n/gm, "")
  .replace(/<!-- próxima versão -->[\s\S]*?<!-- \/próxima versão -->/g, "");

// o middleware insere o valor como HTML: o texto é escapado antes de virar <code> e <strong>
const escapa = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
export const linha = (s) => escapa(s).replace(/`([^`]+)`/g, "<code>$1</code>").replace(/\*\*(.+?)\*\*/g, "<strong>$1</strong>");

// o Markdown que os .md usam: parágrafos e listas com "- "
export function blocos(md) {
  return md.split(/\n\s*\n/).map((bloco) => {
    const linhas = bloco.trim().split("\n");
    if (!linhas[0].startsWith("- ")) return `<p>${linha(linhas.join(" "))}</p>`;
    const itens = [];
    for (const l of linhas) l.startsWith("- ") ? itens.push(l.slice(2)) : (itens[itens.length - 1] += " " + l.trim());
    return `<ul>${itens.map((i) => `<li>${linha(i)}</li>`).join("")}</ul>`;
  }).join("");
}

// cabeçalho entre --- e o corpo, já sem os trechos da próxima versão
function documento(caminho, texto) {
  const falha = (msg) => new Error(`${DOCS}${caminho}: ${msg}`);
  const t = corta(texto);
  if (t.includes("<!--")) throw falha("marca de próxima versão sem o fim <!-- /próxima versão -->");
  const partes = /^---\n([\s\S]*?)\n---\n([\s\S]*)$/.exec(t);
  if (!partes) throw falha("sem o cabeçalho entre ---");
  // só o primeiro ":" separa o campo, porque o texto pode ter "16:9"
  const f = Object.fromEntries(partes[1].split("\n").map((l) => [l.slice(0, l.indexOf(":")).trim(), l.slice(l.indexOf(":") + 1).trim()]));
  if (!STATUS.includes(f.status)) throw falha(`status "${f.status}" não é ${STATUS.join(" nem ")}`);
  if (!f.title || !f.summary || !Number(f.order)) throw falha("falta title, summary ou order");
  return { f, corpo: partes[2].trim(), falha };
}

// docs/funcionalidades/<ferramenta>/index.md: o nome e o parágrafo de abertura da ferramenta
export function ferramenta(pasta, texto) {
  const { f, corpo, falha } = documento(`${pasta}/index.md`, texto);
  if (f.id !== pasta) throw falha(`id "${f.id}" diferente do nome da pasta`);
  if (!corpo) throw falha("falta o parágrafo de abertura");
  return { id: f.id, ancora: ANCORA[f.id] ?? f.id, ordem: Number(f.order), publica: f.status === "disponível", chaves: { title: linha(f.title), lead: blocos(corpo) } };
}

export function funcionalidade(caminho, texto) {
  const { f, corpo, falha } = documento(caminho, texto);
  if (f.id !== caminho.split("/").pop().replace(/\.md$/, "")) throw falha(`id "${f.id}" diferente do nome do arquivo`);
  if (f.group && !(f.group in SUBGRUPOS)) throw falha(`group "${f.group}" fora da lista: ${Object.keys(SUBGRUPOS).join("; ")}`);
  const partes = corpo.split(/^## (.+)\n/m);
  const secoes = {};
  for (let i = 1; i < partes.length; i += 2) secoes[partes[i].trim()] = partes[i + 1].trim();
  const chaves = { title: linha(f.title), summary: linha(f.summary) };
  for (const [titulo, chave] of Object.entries(SECOES)) {
    if (!secoes[titulo]) throw falha(`falta a seção ## ${titulo}`);
    chaves[chave] = blocos(secoes[titulo]);
  }
  return { id: f.id, grupo: f.group ? SUBGRUPOS[f.group] : "", ordem: Number(f.order), publica: f.status === "disponível", chaves };
}

// Todas as ferramentas, cada uma com todas as suas funcionalidades, publicadas ou não, na ordem da página.
export function documentacao() {
  const pastas = readdirSync(new URL(DOCS, raiz), { withFileTypes: true }).filter((d) => d.isDirectory()).map((d) => d.name);
  const grupos = ["", ...Object.values(SUBGRUPOS)];
  const ids = new Set();
  return pastas.map((pasta) => {
    const arquivos = readdirSync(new URL(`${DOCS}${pasta}/`, raiz)).filter((a) => a.endsWith(".md"));
    if (!arquivos.includes("index.md")) throw new Error(`${DOCS}${pasta}: falta o index.md da ferramenta`);
    const recursos = arquivos.filter((a) => a !== "index.md").map((a) => funcionalidade(`${pasta}/${a}`, ler(`${DOCS}${pasta}/${a}`)));
    for (const r of recursos) { if (ids.has(r.id)) throw new Error(`${DOCS}${pasta}/${r.id}.md: id repetido em outra ferramenta`); ids.add(r.id); }
    recursos.sort((a, b) => grupos.indexOf(a.grupo) - grupos.indexOf(b.grupo) || a.ordem - b.ordem || a.id.localeCompare(b.id));
    return { ...ferramenta(pasta, ler(`${DOCS}${pasta}/index.md`)), recursos };
  }).sort((a, b) => a.ordem - b.ordem || a.id.localeCompare(b.id));
}

function miolo(ferramentas, en) {
  const x = (k) => `data-i18n="${k}">${en[k]}`;
  const ico = (a) => `<svg class="ico" aria-hidden="true"><use href="/recursos.svg?v=2#${a}"/></svg>`;
  const grupos = (t) => [...new Set(t.recursos.map((r) => r.grupo))];
  const item = (r, h) => {
    const k = (c) => x(`features.f.${r.id}.${c}`);
    return `          <details class="recurso" id="${r.id}">
            <summary>
              <span class="nome" role="heading" aria-level="${h.slice(1)}" ${k("title")}</span>
              <span class="resumo" ${k("summary")}</span>
            </summary>
            <div class="conteudo">
              <div class="faz" ${k("what")}</div>
${r.id === "zoom-automatico" ? `              <video controls playsinline muted preload="none" src="/video/zoom.mp4" aria-label="${en["features.f.zoom-automatico.title"]}" data-i18n-attr="aria-label:features.f.zoom-automatico.title"></video>\n` : ""}              <div class="detalhes">
                <div><p class="rotulo" ${x("features.where")}</p><div ${k("where")}</div></div>
                <div><p class="rotulo" ${x("features.how")}</p><div ${k("how")}</div></div>
              </div>
              <blockquote class="dor" ${k("pain")}</blockquote>
            </div>
          </details>`;
  };
  // numa ferramenta com subgrupos, o subgrupo é o h3 e a funcionalidade desce para h4
  const secao = (t) => {
    const comGrupos = t.recursos.some((r) => r.grupo);
    const corpo = grupos(t).map((g) => [
      g ? `          <h3 class="subgrupo" id="${g}">${ico(g)}<span ${x(`features.g.${g}`)}</span></h3>` : "",
      ...t.recursos.filter((r) => r.grupo === g).map((r) => item(r, comGrupos ? "h4" : "h3")),
    ].filter(Boolean).join("\n")).join("\n");
    return `        <section class="ferramenta" id="${t.ancora}">
          <h2>${ico(t.ancora)}<span ${x(`features.t.${t.id}.title`)}</span></h2>
          <div class="abertura" ${x(`features.t.${t.id}.lead`)}</div>
${corpo}
        </section>`;
  };
  const indice = ferramentas.map((t) => [
    `        <a href="#${t.ancora}">${ico(t.ancora)}<span ${x(`features.t.${t.id}.title`)}</span></a>`,
    ...grupos(t).filter(Boolean).map((g) => `        <a class="sub" href="#${g}"><span ${x(`features.g.${g}`)}</span></a>`),
  ].join("\n")).join("\n");
  return `
  <div class="wrap">
    <div class="capa-interna">
      <div class="paisagem" aria-hidden="true"><div class="dia"></div><div class="noite"></div></div>
      <h1 ${x("features.h1")}</h1>
      <p class="lead" ${x("features.lead")}</p>
      <label class="busca" hidden>${ico("search")}<input type="search" placeholder="${en["features.search"]}" aria-label="${en["features.search"]}" data-i18n-attr="placeholder:features.search,aria-label:features.search"></label>
    </div>
    <div class="recursos">
      <nav class="indice" aria-label="${en["features.nav"]}" data-i18n-attr="aria-label:features.nav">
${indice}
      </nav>
      <div class="ferramentas">
        <div role="status"><p class="matches" hidden><span ${x("features.matches")}</span> <strong></strong></p><p class="empty" hidden ${x("features.empty")}</p></div>
${ferramentas.map(secao).join("\n")}
        <p class="fine" ${x("features.fine")}</p>
        <p style="margin-top:24px"><a class="btn" href="/#baixar"><span ${x("home.dl")}</span></a></p>
      </div>
    </div>
  </div>
`;
}

// as chaves features.t.* e features.f.* saem todas e entram de novo no lugar da primeira (ou depois da última features.*)
const geradas = (k) => k.startsWith("features.t.") || k.startsWith("features.f.");
function comChaves(json, novas) {
  const todas = Object.entries(json);
  const resto = todas.filter(([k]) => !geradas(k));
  const primeira = todas.findIndex(([k]) => geradas(k));
  const lugar = primeira >= 0 ? primeira : resto.findLastIndex(([k]) => k.startsWith("features.")) + 1;
  return JSON.stringify(Object.fromEntries([...resto.slice(0, lugar), ...Object.entries(novas), ...resto.slice(lugar)]), null, 2) + "\n";
}

// Devolve o texto que a página e o pt-br.json devem ter, sem gravar nada. Só vai ao ar o que tem status disponível.
export function gerar() {
  const en = JSON.parse(ler("site/i18n/en.json"));
  const ferramentas = documentacao().filter((t) => t.publica).map((t) => ({ ...t, recursos: t.recursos.filter((r) => r.publica) }));
  const pt = {};
  for (const t of ferramentas) {
    for (const [c, v] of Object.entries(t.chaves)) pt[`features.t.${t.id}.${c}`] = v;
    for (const r of t.recursos) for (const [c, v] of Object.entries(r.chaves)) pt[`features.f.${r.id}.${c}`] = v;
  }
  const subgrupos = ferramentas.flatMap((t) => t.recursos.map((r) => r.grupo)).filter(Boolean).map((g) => `features.g.${g}`);
  const faltam = [...Object.keys(pt), ...new Set(subgrupos), "features.h1", "features.lead", "features.fine", "features.nav", "features.search", "features.empty", "features.matches", "features.how", "features.where"].filter((k) => !(k in en));
  if (faltam.length) throw new Error(`faltam no site/i18n/en.json (traduza para o inglês):\n${faltam.join("\n")}`);
  const html = ler(PAGINA);
  const [antes, resto] = html.split(COMECO);
  if (resto === undefined || !resto.includes(FIM)) throw new Error(`${PAGINA}: sem as marcas ${COMECO} e ${FIM}`);
  return { pagina: antes + COMECO + miolo(ferramentas, en) + FIM + resto.slice(resto.indexOf(FIM) + FIM.length), ptbr: comChaves(JSON.parse(ler(PT_BR)), pt), ferramentas };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const { pagina, ptbr, ferramentas } = gerar();
  writeFileSync(new URL(PAGINA, raiz), pagina);
  writeFileSync(new URL(PT_BR, raiz), ptbr);
  const n = ferramentas.reduce((s, t) => s + t.recursos.length, 0);
  console.log(`recursos: ${ferramentas.length} ferramentas e ${n} funcionalidades em ${PAGINA} e ${PT_BR}`);
}
