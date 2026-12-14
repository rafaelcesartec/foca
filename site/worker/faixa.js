// "bytes=0-99" de um arquivo de 1000 bytes -> { inicio: 0, fim: 99 }. Pedido que não dá para ler (várias faixas, unidade
// estranha) -> null, e o arquivo vai inteiro; faixa fora do arquivo -> { invalida: true }, que vira 416.
export function faixa(pedido, total) {
  const m = /^bytes=(\d*)-(\d*)$/.exec(pedido.trim());
  if (!m || (m[1] === "" && m[2] === "")) return null;
  if (m[1] === "") {
    const n = Number(m[2]); // "bytes=-500": os últimos 500
    return n === 0 ? { invalida: true } : { inicio: Math.max(0, total - n), fim: total - 1 };
  }
  const inicio = Number(m[1]);
  const fim = m[2] === "" ? total - 1 : Math.min(Number(m[2]), total - 1);
  return inicio >= total || inicio > fim ? { invalida: true } : { inicio, fim };
}
