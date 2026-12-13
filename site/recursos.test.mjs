// Roda com: node site/recursos.test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { PAGINA, PT_BR, blocos, corta, documentacao, ferramenta, funcionalidade, gerar } from "./recursos.mjs";

// a página e o pt-br.json são o que o gerador produz dos .md: quem muda um .md roda o gerador
const ler = (c) => readFileSync(new URL(`../${c}`, import.meta.url), "utf8");
const { pagina, ptbr } = gerar();
assert.ok(ler(PAGINA) === pagina, `${PAGINA} não bate com docs/funcionalidades: rode node site/recursos.mjs`);
assert.ok(ler(PT_BR) === ptbr, `${PT_BR} não bate com docs/funcionalidades: rode node site/recursos.mjs`);

// o Markdown dos .md: texto escapado (o middleware insere como HTML), código, negrito com código dentro, lista e parágrafo
assert.equal(blocos("- **Pelo comando `foca`:** `foca zoom <gravação>` & mais\n- dois"), "<ul><li><strong>Pelo comando <code>foca</code>:</strong> <code>foca zoom &lt;gravação&gt;</code> &amp; mais</li><li>dois</li></ul>");
assert.equal(blocos("Uma linha\ne a outra.\n\nOutro parágrafo."), "<p>Uma linha e a outra.</p><p>Outro parágrafo.</p>");

// próxima versão: a marca dentro da frase tira o trecho, em linhas próprias tira as linhas
assert.equal(corta("Lixo<!-- próxima versão -->, e duplicar<!-- /próxima versão -->.\n- a\n<!-- próxima versão -->\n- b\n<!-- /próxima versão -->\n- c\n"), "Lixo.\n- a\n- c\n");
const md = (extra) => `---\nid: x\ntitle: X\nsummary: Em 16:9.\ngroup: Zoom e cursor\nstatus: disponível\norder: 10\n---\n\n## A dor\n\nDói.\n\n## O que faz\n\nFaz.${extra}\n\n## Como funciona\n\n- Assim.\n\n## Onde fica\n\n- Ali.\n`;
assert.equal(funcionalidade("editor/x.md", md("")).chaves.summary, "Em 16:9.");
assert.equal(funcionalidade("editor/x.md", md("")).grupo, "zoom");
assert.equal(funcionalidade("editor/x.md", md("").replace("group: Zoom e cursor\n", "")).grupo, "");
assert.throws(() => funcionalidade("editor/x.md", md("<!-- próxima versão --> sem fim")), /sem o fim/);
assert.throws(() => funcionalidade("editor/x.md", md("").replace("Zoom e cursor", "Outro")), /fora da lista/);
assert.throws(() => funcionalidade("editor/x.md", md("").replace("## Onde fica", "## Onde")), /falta a seção ## Onde fica/);

// a ferramenta: id igual à pasta, abertura obrigatória, e o gravador e a IA guardam as âncoras do menu do topo
const indice = "---\nid: gravador\ntitle: Gravador\nsummary: Grave.\nstatus: disponível\norder: 10\n---\n\nAbre.\n";
assert.deepEqual(ferramenta("gravador", indice).chaves, { title: "Gravador", lead: "<p>Abre.</p>" });
assert.equal(ferramenta("gravador", indice).ancora, "record");
assert.throws(() => ferramenta("outra", indice), /nome da pasta/);
assert.throws(() => ferramenta("gravador", indice.replace("Abre.\n", "")), /abertura/);

// as âncoras do menu do topo de todas as páginas continuam existindo
for (const a of ["record", "zoom", "keys", "edit", "look", "ai"]) assert.ok(pagina.includes(`id="${a}"`), `falta a âncora #${a}`);

// só vai ao ar o que está disponível, e nada do que é da próxima versão
for (const t of documentacao()) {
  assert.equal(pagina.includes(`data-i18n="features.t.${t.id}.title"`), t.publica, `${t.id}: na página só entra ferramenta disponível`);
  for (const r of t.recursos) assert.equal(pagina.includes(`id="${r.id}"`), t.publica && r.publica, `${r.id}: na página só entra status disponível`);
}
for (const [k, v] of Object.entries(JSON.parse(ptbr))) if (/^features\.[tf]\./.test(k)) assert.ok(!/próxima versão/i.test(v), `${k}: texto da próxima versão`);

console.log(`recursos: ok (${documentacao().length} ferramentas)`);

// O vídeo real fica só no recurso de zoom, e cada link da inicial precisa abrir um recurso publicado.
assert.equal(pagina.match(/src="\/video\/zoom.mp4"/g)?.length, 1);
for (const [, id] of ler("site/public/index.html").matchAll(/href="\/features\/#([^"]+)"/g)) {
  assert.ok(pagina.includes(`<details class="recurso" id="${id}">`), id);
}
