// O mar atrás do site, movido pela profundidade (0 a 1) da seção no meio da tela (data-depth de cada seção). No topo (0) é um
// shader WebGL: a água calma do Ártico ao amanhecer, com a bola vermelha de gravar boiando, e o mergulho logo abaixo dela.
// Descendo, as fotos de verdade cobrem o canvas, que então para de desenhar: o gelo visto de baixo no meio e a noite polar
// com a aurora no fim. Clicar na água do topo faz o que o Foca faz: o anel do clique e o zoom naquele ponto.
// Sem WebGL, ou com menos movimento pedido, a foto da frente (img/frente) fica no lugar do shader, sem animação.
// Para capturas: ?freeze=<segundos> para o tempo e ?depth=<0..1> fixa a profundidade.
(() => {
  const canvas = document.getElementById("mar");
  if (!canvas) return;
  const raiz = document.documentElement;
  const corpo = document.body;
  const params = new URLSearchParams(location.search);
  const congelado = params.has("freeze") ? Number(params.get("freeze")) || 0 : null;
  const forcada = params.has("depth") ? Math.min(1, Math.max(0, Number(params.get("depth")) || 0)) : null;
  const parado = matchMedia("(prefers-reduced-motion: reduce)").matches;
  const PALAVRA = { surface: 0, ice: 0.5, night: 1 };
  const passo = (x) => { x = Math.min(1, Math.max(0, x)); return x * x * (3 - 2 * x); }; // o smoothstep do Foca (CursorTrack.swift)

  // profundidade: entre o centro de uma seção e o da seguinte, com um patamar em cada uma
  let ancoras = [];
  const medir = () => {
    ancoras = [...document.querySelectorAll("main [data-depth]")].map((s) => {
      const r = s.getBoundingClientRect();
      return { y: r.top + scrollY + r.height / 2, d: Number(s.dataset.depth) };
    });
  };
  const alvo = () => {
    if (forcada !== null) return forcada;
    if (!ancoras.length) return PALAVRA[corpo.dataset.depth] ?? 0;
    const c = scrollY + innerHeight / 2;
    if (c <= ancoras[0].y) return ancoras[0].d;
    for (let i = 1; i < ancoras.length; i++) {
      const a = ancoras[i - 1], b = ancoras[i];
      if (c < b.y) return a.d + (b.d - a.d) * passo((c - a.y) / (b.y - a.y));
    }
    return ancoras[ancoras.length - 1].d;
  };
  let profundidade = 0;

  // o topo acompanha a luz: transparente parado sobre o céu, vidro claro na superfície, vidro escuro no fundo
  const barra = document.querySelector(".nav");
  const tom = (d) => {
    // o topo só fica escuro quando a linha d'água (a lente do shader, até 0,17) já passou por ele
    corpo.dataset.depth = d < 0.17 ? "surface" : d < 0.9 ? "ice" : "night";
    barra?.classList.toggle("sobre", scrollY < 8 && d < 0.05);
  };

  // as fotos por cima do canvas: o gelo entra logo depois do mergulho, a aurora no fim (a de baixo fica coberta pela de cima)
  const fotos = [...document.querySelectorAll(".mar-fotos img")];
  const [, gelo, noite] = fotos;
  const cobrir = (d) => {
    if (gelo) gelo.style.opacity = passo((d - 0.1) / 0.14).toFixed(3);
    // mais fundo, menos luz: a foto do gelo escurece até a aurora entrar
    if (gelo) gelo.style.filter = `brightness(${(1 - 0.4 * passo((d - 0.26) / 0.54)).toFixed(3)})`;
    if (noite) noite.style.opacity = passo((d - 0.8) / 0.16).toFixed(3);
    // só conta como coberto com a foto já carregada: um link direto para o fim não pode mostrar o canvas vazio
    return d >= 0.24 && gelo?.complete && gelo.naturalWidth > 0;
  };

  // o clique na água: o anel no DOM (serve aos dois caminhos), a ondulação e o zoom no shader
  const ZOOM = 1.6, RAMPA = 0.6, PAUSA = 0.6;
  let clique = null; // { x, y em 0..1 da tela, t em ms }
  const conteudo = document.querySelector(".hero .conteudo");
  const dica = document.querySelector(".dica");
  // a dica mora sobre a água do topo; rolando, ela passaria sobre a seção seguinte, então some
  const longe = () => dica?.classList.toggle("longe", scrollY > innerHeight * 0.12);
  addEventListener("scroll", longe, { passive: true });
  longe();
  const zoomEm = (idade) => (idade < RAMPA ? passo(idade / RAMPA) : idade < RAMPA + PAUSA ? 1 : 1 - passo((idade - RAMPA - PAUSA) / RAMPA));
  document.querySelector(".agua")?.addEventListener("click", (e) => {
    if (profundidade > 0.05) return;
    const anel = document.createElement("div");
    anel.className = "anel";
    anel.style.left = `${e.clientX}px`;
    anel.style.top = `${e.clientY}px`;
    anel.addEventListener("animationend", () => anel.remove());
    corpo.append(anel);
    dica?.classList.add("lida");
    if (parado || !gl) return;
    clique = { x: e.clientX / innerWidth, y: 1 - e.clientY / innerHeight, t: performance.now() };
    if (conteudo) {
      const r = conteudo.getBoundingClientRect();
      conteudo.style.setProperty("--zx", `${e.clientX - r.left}px`);
      conteudo.style.setProperty("--zy", `${e.clientY - r.top}px`);
    }
    pedir();
  });

  // ---------- sem WebGL ou com menos movimento: a foto da frente no lugar do shader, as outras por cima como sempre ----------
  const semGl = () => {
    raiz.classList.add("sem-gl");
    canvas.remove();
    for (const f of fotos) f.addEventListener("load", () => raiz.classList.add("mar-pronto"), { once: true });
    const pintar = () => {
      profundidade = alvo();
      tom(profundidade);
      cobrir(profundidade);
    };
    addEventListener("scroll", pintar, { passive: true });
    addEventListener("resize", () => { medir(); pintar(); });
    addEventListener("load", () => { medir(); pintar(); });
    medir();
    pintar();
  };

  const gl = parado ? null : canvas.getContext("webgl", { alpha: false, antialias: false, depth: false, stencil: false, preserveDrawingBuffer: congelado !== null });
  if (!gl) { semGl(); return; }

  const VERT = "attribute vec2 a;varying vec2 vUv;void main(){vUv=a*.5+.5;gl_Position=vec4(a,0.,1.);}";
  const FRAG = `precision highp float;
varying vec2 vUv;
uniform vec2 uRes;
uniform float uTime, uDepth, uHz, uZoom;
uniform vec2 uZc;
uniform vec3 uClick;
uniform vec4 uBall;

float hash(vec2 p){ p=fract(p*vec2(123.34,456.21)); p+=dot(p,p+45.32); return fract(p.x*p.y); }
float noise(vec2 p){ vec2 i=floor(p), f=fract(p); vec2 u=f*f*(3.-2.*f);
  return mix(mix(hash(i),hash(i+vec2(1.,0.)),u.x), mix(hash(i+vec2(0.,1.)),hash(i+1.),u.x), u.y); }
float fbm(vec2 p){ float s=0., a=.5; for(int i=0;i<5;i++){ s+=a*noise(p); p=p*2.03+vec2(1.7,9.2); a*=.5; } return s; }
float fbm3(vec2 p){ float s=0., a=.5; for(int i=0;i<3;i++){ s+=a*noise(p); p=p*2.07+vec2(5.3,1.1); a*=.5; } return s*1.14; }

float ASP;

// ---------- o ar do amanhecer: céu claro com o rosa perto do horizonte e o gelo ao longe ----------
float iceH(float x){
  float b=fbm3(vec2(x*.9+3.,.5));
  float plateau=smoothstep(.34,.52,b);
  float top=.06+.06*smoothstep(.25,.85,fbm3(vec2(x*1.7,7.3)));
  float lumps=(fbm3(vec2(x*4.,4.))-.5)*.05+(noise(vec2(x*13.,1.))-.5)*.016+(noise(vec2(x*40.,2.))-.5)*.005;
  return plateau*(top+lumps)-.003;
}
vec3 airDawn(vec2 uv){
  float x=(uv.x-.5)*ASP, y=uv.y-uHz;
  float t=clamp(y/(1.-uHz),0.,1.);
  vec3 c=mix(vec3(.92,.85,.83), vec3(.88,.89,.91), smoothstep(0.,.35,t));
  c=mix(c, vec3(.72,.8,.87), smoothstep(.3,1.,t));
  float w=fbm(vec2(x*1.1+uTime*.004, y*6.+x*.55));
  c=mix(c, vec3(.99,.94,.93), smoothstep(.56,.84,w)*smoothstep(.12,.4,t)*.45);
  float h=iceH(x);
  if(y<h+.003){
    // o gelo como relevo: a normal vem de um ruído 2D; o sol baixo e quente vem da esquerda, a sombra é azul
    vec2 ip=vec2(x*8.,y*2.2);
    float e=.05;
    float i0=fbm(ip), ix=fbm(ip+vec2(e,0.)), iy=fbm(ip+vec2(0.,e));
    vec3 N=normalize(vec3(-(ix-i0)/e*.5, -(iy-i0)/e*.25, .75));
    float ds=(iceH(x+.004)-iceH(x-.004))/.008;
    N.x+=clamp(ds*.6,-.6,.6);
    N=normalize(N);
    float lit=clamp(dot(N,normalize(vec3(-.75,.35,.55))),0.,1.);
    float rel=y/max(h,1e-3);
    float cre=fbm3(vec2(x*22.,y*40.));
    vec3 ice=mix(vec3(.64,.74,.85), vec3(1.,.93,.88), smoothstep(-.1,.85,lit)*(.82+.25*cre));
    ice=mix(ice, vec3(1.,.965,.95), smoothstep(.86,1.,rel)*.6);
    ice=mix(ice, vec3(.58,.7,.82), (1.-smoothstep(0.,.22,rel))*.5);
    ice=mix(ice, vec3(.92,.86,.84), .08);
    c=mix(c, ice, smoothstep(0.,.0012,h-y));
  }
  return c;
}


// ---------- a bola vermelha: esfera brilhante, luz do alto à esquerda ----------
vec3 ballShade(vec2 q, vec3 sky){
  float nz=sqrt(max(0.,1.-dot(q,q)));
  vec3 N=vec3(q,nz), L=normalize(vec3(-.55,.62,.56));
  vec3 base=vec3(.898,.282,.302);
  float dif=max(dot(N,L),0.);
  vec3 c=base*(.22+.86*dif);
  c*=mix(.5,1.,smoothstep(-1.,.35,q.y));
  vec3 R=reflect(-L,N);
  float sp=pow(max(R.z,0.),70.), soft=pow(max(R.z,0.),9.);
  c+=vec3(1.,.98,.97)*sp*1.3+vec3(1.,.82,.8)*soft*.22;
  c+=sky*pow(1.-nz,3.)*.38;
  c+=vec3(.25,.35,.45)*smoothstep(-.2,-.9,q.y)*.18;
  return c;
}

// ---------- a água: ondas no mundo, reflexo do ar, a ondulação do clique e o reflexo da bola ----------
vec3 water(vec2 uv){
  float dy=max(uHz-uv.y,1e-4);
  float z=.05/dy;
  vec2 w=vec2((uv.x-.5)*ASP*z, z);
  // ondas compridas e deitadas; somem perto do horizonte, onde ficariam menores que um pixel
  vec2 q=w*vec2(7.,26.)+uTime*vec2(.05,.35);
  float e=.08;
  float h0=fbm(q), hx=fbm(q+vec2(e,0.)), hy=fbm(q+vec2(0.,e));
  float near=smoothstep(.002,.08,dy);
  vec2 n=vec2(hx-h0,hy-h0)/e*near;
  float bright=0.;
  if(uClick.z>=0.){
    vec2 dv=vec2((uv.x-uClick.x)*ASP,(uv.y-uClick.y)*3.2);
    float dd=length(dv), wave=0.;
    for(int k=0;k<3;k++){
      float r=(uClick.z-float(k)*.16)*.17;
      if(r>0.) wave+=sin((dd-r)*130.)*exp(-pow((dd-r)*16.,2.))*(1.-float(k)*.3);
    }
    wave*=1.-smoothstep(.5,2.6,uClick.z);
    n+=dv/max(dd,1e-4)*wave*1.4;
    bright=wave;
  }
  vec2 ruv=vec2(uv.x+n.x*.012, uHz+dy*.97+n.y*.035*(.3+dy)+.001);
  ruv.y=min(ruv.y,1.);
  vec3 refl=airDawn(ruv);
  float R=mix(.88,.14,smoothstep(0.,.16,dy));
  vec3 deep=mix(vec3(.28,.41,.56), vec3(.17,.3,.43), smoothstep(0.,.36,dy));
  vec3 c=mix(deep, refl, R);
  c*=.8+.38*clamp(n.y*.5+.5,0.,1.);
  // longos brilhos rosados onde a onda vira para o céu claro
  float glint=smoothstep(.6,.9,h0+n.y*.08)*smoothstep(.0,.03,dy)*(1.-smoothstep(.2,.45,dy));
  c+=vec3(.2,.12,.1)*glint;
  c+=vec3(.06,.07,.08)*bright;
  // gelo partido boiando perto do horizonte
  float f=noise(vec2(w.x*3.,w.y*.9));
  float bits=smoothstep(.8,.84,f)*(1.-smoothstep(.002,.007,dy))*.6;
  c=mix(c, vec3(.95,.94,.95), bits*.9);
  // o reflexo da bola: espelhada na linha d'água dela, esticada pelas ondas
  vec2 bc=uBall.xy; float r=uBall.z, cut=bc.y-.32*r;
  vec2 m=vec2((uv.x+n.x*.012-bc.x)*ASP, 2.*cut-uv.y-bc.y)/r;
  if(uv.y<cut && dot(m,m)<1. && m.y>-.32){
    vec3 bcol=ballShade(m, refl)*.62+deep*.25;
    float a=(1.-smoothstep(.85,1.,length(m)))*(1.-smoothstep(0.,2.4*r,cut-uv.y))*.85;
    c=mix(c, bcol, a);
  }
  vec2 ao=vec2((uv.x-bc.x)*ASP/r*.8,(uv.y-cut)/r*2.6);
  c*=1.-.1*exp(-dot(ao,ao)*1.5);
  return c;
}

vec3 above(vec2 uv){
  vec3 c=uv.y>=uHz ? airDawn(uv) : water(uv);
  vec2 bc=uBall.xy; float r=uBall.z;
  vec2 q=vec2((uv.x-bc.x)*ASP,uv.y-bc.y)/r;
  float cut=-.32+.03*sin(q.x*3.+uTime*1.7);
  float l=length(q);
  if(l<1.02 && q.y>cut-.04){
    vec3 sky=airDawn(vec2(uv.x,uHz+.2));
    vec3 bcol=ballShade(q/max(l,1.)*min(l,1.), sky);
    float aa=1.5/(r*uRes.y);
    float a=(1.-smoothstep(1.-aa,1.,l))*smoothstep(cut-.015,cut+.015,q.y);
    c=mix(c,bcol,a);
    float lip=exp(-pow((q.y-cut)*28.,2.))*step(l,1.);
    c=mix(c, vec3(.92,.9,.92), lip*.25);
  }
  return c;
}

// ---------- embaixo d'água, logo depois do mergulho: a superfície ondulada vista de baixo, os raios e as partículas ----------
// (mais fundo, a foto do gelo cobre o canvas e ele nem desenha)
vec3 under(vec2 uv, float d){
  float x=(uv.x-.5)*ASP;
  float yc=mix(.8,.6,smoothstep(.22,.5,d));
  // a água: clara logo abaixo da superfície, azul saturado no meio, quase preta no fundo
  float g=clamp((yc-uv.y)/yc,0.,1.);
  vec3 col=mix(vec3(.16,.38,.52), vec3(.03,.29,.46), smoothstep(0.,.5,g));
  col=mix(col, vec3(.02,.17,.31), smoothstep(.42,.8,g));
  col=mix(col, vec3(.012,.07,.15), smoothstep(.75,1.,g));
  if(uv.y>yc){
    float dz=uv.y-yc, z=.05/dz;
    vec2 q=vec2(x*z, z)*vec2(1.3,2.)+uTime*vec2(.02,.05);
    float c1=fbm(q*1.6);
    vec3 ceil=mix(vec3(.12,.32,.46), vec3(.3,.48,.6), smoothstep(.45,.78,c1));
    ceil=mix(ceil, col, smoothstep(.14,0.,dz));
    col=mix(col, ceil, smoothstep(0.,.004,dz));
  }
  // raios de luz inclinados, que somem para baixo
  float a=x+(yc-uv.y)*.35;
  float ray=noise(vec2(a*14.,uTime*.06))*noise(vec2(a*5.3+3.,uTime*.04+2.));
  ray=pow(ray,1.6)*smoothstep(-.7,0.,uv.y-yc)*step(uv.y,yc);
  col+=vec3(.16,.34,.46)*ray*.3;
  // partículas em suspensão subindo devagar
  for(int k=0;k<2;k++){
    float sc=k==0?30.:60.;
    vec2 pp=vec2(x,uv.y+uTime*(k==0?.012:.006))*sc;
    vec2 id=floor(pp), f=fract(pp)-.5;
    float hs=hash(id+float(k)*17.);
    vec2 o=vec2(hash(id+3.1),hash(id+7.7))-.5;
    float pd=length(f-o*.7);
    float part=smoothstep(k==0?.08:.06,0.,pd)*step(.9,hs);
    col+=vec3(.7,.86,.95)*part*(k==0?.3:.16)*step(uv.y,yc)*smoothstep(0.,.5,uv.y);
  }
  return col;
}

// teto de luminância (linear) com joelho suave: o texto claro das seções escuras precisa de fundo escuro em qualquer ponto
vec3 teto(vec3 c, float m){
  vec3 l=pow(max(c,0.),vec3(2.2)); float L=dot(l,vec3(.2126,.7152,.0722)), k=m*.6;
  float Lc=L<k?L:k+(m-k)*(1.-exp(-(L-k)/(m-k)));
  return c*pow(Lc/max(L,1e-5),1./2.2);
}
void main(){
  ASP=uRes.x/uRes.y;
  vec2 uv=uZc+(vUv-uZc)/uZoom;
  float d=uDepth;
  float lens=smoothstep(.05,.21,d);
  float yl=mix(-.2,1.2,lens);
  yl+=.01*sin(uv.x*8.+uTime*1.2)+.006*sin(uv.x*21.-uTime*1.9);
  vec3 col;
  if(uv.y>yl+.02) col=above(uv);
  else if(uv.y<yl-.02) col=under(uv,d);
  else col=mix(under(uv,d), above(uv), smoothstep(yl-.02,yl+.02,uv.y));
  // a linha d'água na lente: um fio claro com a sombra logo abaixo
  float lw=uv.y-yl;
  col=mix(col, col*1.35+.05, exp(-pow(lw*220.,2.))*.6);
  col*=1.-.18*exp(-pow((lw+.012)*90.,2.));
  // embaixo d'água, tudo abaixo de 0,1 de luminância
  col=mix(col, teto(col,.1), smoothstep(.1,.2,d));
  vec2 v=vUv-.5;
  col*=1.-.16*dot(v,v)*1.6;
  col+=(hash(gl_FragCoord.xy+fract(uTime*7.))-.5)/255.;
  gl_FragColor=vec4(col,1.);
}`;

  const shader = (tipo, fonte) => {
    const s = gl.createShader(tipo);
    gl.shaderSource(s, fonte);
    gl.compileShader(s);
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
    return s;
  };
  let prog;
  try {
    prog = gl.createProgram();
    gl.attachShader(prog, shader(gl.VERTEX_SHADER, VERT));
    gl.attachShader(prog, shader(gl.FRAGMENT_SHADER, FRAG));
    gl.linkProgram(prog);
    if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(prog));
  } catch (erro) {
    console.warn("mar.js:", erro);
    semGl();
    return;
  }
  gl.useProgram(prog);
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
  const loc = gl.getAttribLocation(prog, "a");
  gl.enableVertexAttribArray(loc);
  gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
  const u = Object.fromEntries(["uRes", "uTime", "uDepth", "uHz", "uZoom", "uZc", "uClick", "uBall"].map((n) => [n, gl.getUniformLocation(prog, n)]));
  canvas.addEventListener("webglcontextlost", (e) => { e.preventDefault(); cancelAnimationFrame(quadro); semGl(); });

  // resolução: no máximo 1,5 pixel por ponto; desce sozinha se os quadros passam do tempo
  let escala = 1, largura = 0, altura = 0;
  const ajustar = () => {
    const dpr = Math.min(devicePixelRatio || 1, 1.5) * escala;
    largura = Math.max(1, Math.round(canvas.clientWidth * dpr));
    altura = Math.max(1, Math.round(canvas.clientHeight * dpr));
    if (canvas.width !== largura || canvas.height !== altura) { canvas.width = largura; canvas.height = altura; }
  };

  const inicio = performance.now();
  let quadro = 0, ultimo = 0, lentos = 0, pronto = false;
  const desenhar = (agora = performance.now()) => {
    const alvoD = alvo();
    // a profundidade persegue o alvo com folga: a cor muda macia mesmo com rolagem aos saltos
    profundidade = congelado !== null || !pronto ? alvoD : profundidade + (alvoD - profundidade) * Math.min(1, (agora - (ultimo || agora)) / 120);
    tom(profundidade);
    // coberto pela foto, o shader não aparece: não desenha (bateria)
    const coberto = cobrir(profundidade) && !clique;
    if (coberto) return fim(agora, true);
    ajustar();
    const deitado = canvas.clientWidth >= canvas.clientHeight;
    const hz = deitado ? 0.38 : 0.3;
    const tempo = congelado ?? (agora - inicio) / 1000;
    const idade = clique ? (agora - clique.t) / 1000 : -1;
    const z = clique ? zoomEm(idade) : 0;
    if (clique && idade > 2 * RAMPA + PAUSA + 1.4) clique = null;
    if (conteudo) conteudo.style.scale = z ? (1 + 0.035 * z).toFixed(4) : "";
    gl.viewport(0, 0, largura, altura);
    gl.uniform2f(u.uRes, largura, altura);
    gl.uniform1f(u.uTime, tempo);
    gl.uniform1f(u.uDepth, profundidade);
    gl.uniform1f(u.uHz, hz);
    gl.uniform1f(u.uZoom, 1 + (ZOOM - 1) * z);
    gl.uniform2f(u.uZc, clique?.x ?? 0.5, clique?.y ?? 0.5);
    gl.uniform3f(u.uClick, clique?.x ?? 0, clique?.y ?? 0, idade);
    // a bola: à direita do centro, um pouco abaixo do horizonte, subindo e descendo devagar
    gl.uniform4f(u.uBall, deitado ? 0.69 : 0.76, hz - (deitado ? 0.07 : 0.075) + 0.0025 * Math.sin(tempo * 1.1), deitado ? 0.042 : 0.032, 0);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    // quadros acima de 28 ms em sequência: renderiza menor (até a metade)
    if (ultimo && congelado === null) {
      lentos = agora - ultimo > 28 ? lentos + 1 : 0;
      if (lentos > 20 && escala > 0.5) { escala = Math.max(0.5, escala - 0.15); lentos = 0; }
    }
    return fim(agora, false);
  };
  const fim = (agora, coberto) => {
    if (!pronto) { pronto = true; raiz.classList.add("mar-pronto"); }
    ultimo = agora;
    return coberto;
  };
  const ciclo = (agora) => {
    quadro = 0;
    const coberto = desenhar(agora);
    // segue pedindo quadros enquanto a profundidade chega; coberto pela foto, ou com o tempo congelado, para até a próxima rolagem
    if (Math.abs(alvo() - profundidade) > 1e-3 || (!coberto && (congelado === null || clique))) pedir();
  };
  const pedir = () => { if (!quadro && !document.hidden) quadro = requestAnimationFrame(ciclo); };

  medir();
  desenhar();
  pedir();
  addEventListener("scroll", () => { if (congelado !== null) desenhar(); pedir(); }, { passive: true });
  addEventListener("resize", () => { medir(); desenhar(); pedir(); });
  addEventListener("load", () => { medir(); pedir(); });
  new ResizeObserver(() => medir()).observe(document.querySelector("main") ?? corpo);
  document.addEventListener("visibilitychange", () => { if (document.hidden) { cancelAnimationFrame(quadro); quadro = 0; } else { ultimo = 0; pedir(); } });
})();
