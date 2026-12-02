import CoreImage
import Metal
import Synchronization

/// O orbe, com o movimento das esferas de voz da página do ElevenLabs (estudado com o reanimate): uma imagem
/// de líquido parada, nas duas cores, vista através de uma esfera e deformada por dois ruídos, um ruído "dobrado" sobre
/// si mesmo empurrado ao longo da superfície da esfera e um ruído simplex. As cores ficam presas na imagem; só a forma
/// escorre. A voz acelera o tempo dos ruídos (pela fala acumulada) e acende um anel de brilho que gira. A imagem e o
/// código são do Foca; desenhado na GPU, num kernel Metal dentro do Core Image.
enum AudioOrb {
    /// O orbe de diâmetro `size`, de (0, 0) a (size, size). `time`: segundos do vídeo editado (o orbe não segue os cortes); `voice`: a voz agora, de 0 a
    /// 1; `spoken`: segundos de fala acumulados até agora (a voz alta conta 1 por segundo).
    static func image(size: Double, colors: [String], time: Double, voice: Double, spoken: Double) -> CIImage {
        guard size >= 2 else { return CIImage.empty() }
        let light = colors.first.flatMap(CIColor.init(hex:)) ?? .white
        let dark = colors.dropFirst().first.flatMap(CIColor.init(hex:)) ?? light
        var params = Params(dark: SIMD4(Float(dark.red), Float(dark.green), Float(dark.blue), 0),
                            light: SIMD4(Float(light.red), Float(light.green), Float(light.blue), 0),
                            time: Float(time), voice: Float(min(max(voice, 0), 1)), spoken: Float(max(spoken, 0)),
                            size: Float(size))
        let data = Data(bytes: &params, count: MemoryLayout<Params>.stride)
        return (try? Kernel.apply(withExtent: CGRect(x: 0, y: 0, width: size, height: size), inputs: nil,
                                  arguments: ["params": data])) ?? CIImage.empty()
    }

    /// Compila o shader do orbe agora (uma vez por execução), fora do caminho de um quadro.
    static func warmUp() {
        var pixel = [UInt8](repeating: 0, count: 4)
        RenderContext.shared.render(image(size: 8, colors: [], time: 0, voice: 0, spoken: 0), toBitmap: &pixel, rowBytes: 4,
                                    bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
    }

    /// Igual ao `OrbParams` do shader: os float4 primeiro, para o alinhamento bater.
    private struct Params {
        var dark, light: SIMD4<Float>
        var time, voice, spoken, size: Float
    }

    private final class Kernel: CIImageProcessorKernel {
        /// O shader compilado na primeira vez, por aparelho (a GPU do Mac).
        private static let pipeline = Mutex<(device: ObjectIdentifier, state: any MTLComputePipelineState)?>(nil)

        override class func process(with inputs: [any CIImageProcessorInput]?, arguments: [String: Any]?,
                                     output: any CIImageProcessorOutput) throws {
            guard let buffer = output.metalCommandBuffer, let texture = output.metalTexture,
                  var data = arguments?["params"] as? Data else { throw FocaError.message(String(localized: "O orbe precisa da GPU (Metal).")) }
            let state = try pipeline.withLock { cached in
                if let cached, cached.device == ObjectIdentifier(buffer.device) { return cached.state }
                let library = try buffer.device.makeLibrary(source: shader, options: nil)
                guard let function = library.makeFunction(name: "audioOrb") else { throw FocaError.message(String(localized: "Shader do orbe sem a função.")) }
                let state = try buffer.device.makeComputePipelineState(function: function)
                cached = (ObjectIdentifier(buffer.device), state)
                return state
            }
            guard let encoder = buffer.makeComputeCommandEncoder() else { return }
            // A textura pode ser maior que a região pedida (o Core Image reaproveita uma maior): só a região é nossa.
            let region = output.region.integral
            var area = SIMD4(Float(region.minX), Float(region.minY), Float(region.width), Float(region.height))
            encoder.setComputePipelineState(state)
            encoder.setTexture(texture, index: 0)
            data.withUnsafeMutableBytes { encoder.setBytes($0.baseAddress!, length: $0.count, index: 0) }
            encoder.setBytes(&area, length: MemoryLayout<SIMD4<Float>>.size, index: 1)
            let width = min(Int(region.width), texture.width), height = min(Int(region.height), texture.height)
            encoder.dispatchThreadgroups(MTLSize(width: (width + 15) / 16, height: (height + 15) / 16, depth: 1),
                                         threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
            encoder.endEncoding()
        }
    }

    private static let shader = """
    #include <metal_stdlib>
    using namespace metal;

    struct OrbParams {
        float4 dark, light;
        float time, voice, spoken, size;
    };

    float2 hash2(float2 p) {
        return fract(sin(float2(dot(p, float2(127.1, 311.7)), dot(p, float2(269.5, 183.3)))) * 43758.5453);
    }

    // Ruído de gradiente suave, de -0,7 a 0,7, para a imagem de líquido.
    float gnoise(float2 p) {
        float2 i = floor(p);
        float2 f = fract(p);
        float2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
        float a = dot(hash2(i) * 2.0 - 1.0, f);
        float b = dot(hash2(i + float2(1.0, 0.0)) * 2.0 - 1.0, f - float2(1.0, 0.0));
        float c = dot(hash2(i + float2(0.0, 1.0)) * 2.0 - 1.0, f - float2(0.0, 1.0));
        float d = dot(hash2(i + float2(1.0, 1.0)) * 2.0 - 1.0, f - float2(1.0, 1.0));
        return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
    }

    float softFbm(float2 q) {
        float v = 0.0, a = 0.6;
        for (int i = 0; i < 2; i++) { v += a * gnoise(q); q = q * 1.8 + float2(17.1, 9.7); a *= 0.35; }
        return 0.5 + v;
    }

    // A imagem parada de líquido (o papel da foto na página deles), em 0...1: manchas grandes nas duas cores, com
    // fundo escuro e brilho claro onde o líquido se dobra.
    float3 picture(float2 st, constant OrbParams &p) {
        float2 q = (st - 0.5) * 1.7 + float2(3.1, 7.7);
        float2 a = float2(softFbm(q), softFbm(q + float2(5.2, 1.3)));
        float2 b = float2(softFbm(q + 1.8 * a + float2(1.7, 9.2)), softFbm(q + 1.8 * a + float2(8.3, 2.8)));
        // O corpo na cor escura, um terço claro e o brilho de destaque, como na foto deles.
        float shade = smoothstep(0.3, 0.68, softFbm(q + 1.0 * b));
        float3 deep = p.dark.rgb * 0.6, glow = mix(p.light.rgb, float3(1.0), 0.4);
        float3 rgb = shade < 0.5 ? mix(deep, p.dark.rgb, shade * 2.0) : mix(p.dark.rgb, p.light.rgb, shade * 2.0 - 1.0);
        return mix(rgb, glow, smoothstep(0.55, 0.8, b.x) * 0.6);
    }

    // Ruído de valor em 4 oitavas, cada uma girada: o que dobra o líquido.
    float valueNoise(float2 st) {
        float2 i = floor(st), f = fract(st);
        float a = fract(sin(dot(i, float2(12.9898, 78.233))) * 43758.5453);
        float b = fract(sin(dot(i + float2(1.0, 0.0), float2(12.9898, 78.233))) * 43758.5453);
        float c = fract(sin(dot(i + float2(0.0, 1.0), float2(12.9898, 78.233))) * 43758.5453);
        float d = fract(sin(dot(i + float2(1.0, 1.0), float2(12.9898, 78.233))) * 43758.5453);
        float2 u = f * f * (3.0 - 2.0 * f);
        return mix(a, b, u.x) + (c - a) * u.y * (1.0 - u.x) + (d - b) * u.x * u.y;
    }

    float fbm(float2 st) {
        float v = 0.0, a = 0.5;
        float2x2 turn = float2x2(float2(cos(0.5), sin(0.5)), float2(-sin(0.5), cos(0.5)));
        for (int i = 0; i < 4; i++) { v += a * valueNoise(st); st = turn * st * 2.0 + float2(100.0); a *= 0.5; }
        return v;
    }

    // Ruído simplex 3D (Ian McEwan, Ashima Arts; licença MIT, webgl-noise).
    float3 mod289(float3 x) { return x - floor(x / 289.0) * 289.0; }
    float4 mod289(float4 x) { return x - floor(x / 289.0) * 289.0; }
    float4 permute(float4 x) { return mod289(((x * 34.0) + 1.0) * x); }
    float snoise(float3 v) {
        const float2 C = float2(1.0 / 6.0, 1.0 / 3.0);
        float3 i = floor(v + dot(v, C.yyy));
        float3 x0 = v - i + dot(i, C.xxx);
        float3 g = step(x0.yzx, x0.xyz);
        float3 l = 1.0 - g;
        float3 i1 = min(g.xyz, l.zxy), i2 = max(g.xyz, l.zxy);
        float3 x1 = x0 - i1 + C.xxx, x2 = x0 - i2 + C.yyy, x3 = x0 - 0.5;
        i = mod289(i);
        float4 pp = permute(permute(permute(i.z + float4(0.0, i1.z, i2.z, 1.0)) + i.y + float4(0.0, i1.y, i2.y, 1.0))
                            + i.x + float4(0.0, i1.x, i2.x, 1.0));
        float4 j = pp - 49.0 * floor(pp / 49.0);
        float4 x_ = floor(j / 7.0), y_ = floor(j - 7.0 * x_);
        float4 x = (x_ * 2.0 + 0.5) / 7.0 - 1.0, y = (y_ * 2.0 + 0.5) / 7.0 - 1.0;
        float4 h = 1.0 - abs(x) - abs(y);
        float4 b0 = float4(x.xy, y.xy), b1 = float4(x.zw, y.zw);
        float4 s0 = floor(b0) * 2.0 + 1.0, s1 = floor(b1) * 2.0 + 1.0, sh = -step(h, float4(0.0));
        float4 a0 = b0.xzyw + s0.xzyw * sh.xxyy, a1 = b1.xzyw + s1.xzyw * sh.zzww;
        float3 g0 = float3(a0.xy, h.x), g1 = float3(a0.zw, h.y), g2 = float3(a1.xy, h.z), g3 = float3(a1.zw, h.w);
        float4 norm = 1.79284291400159 - 0.85373472095314 * float4(dot(g0, g0), dot(g1, g1), dot(g2, g2), dot(g3, g3));
        g0 *= norm.x; g1 *= norm.y; g2 *= norm.z; g3 *= norm.w;
        float4 m = max(0.6 - float4(dot(x0, x0), dot(x1, x1), dot(x2, x2), dot(x3, x3)), 0.0);
        m = m * m;
        return 42.0 * dot(m * m, float4(dot(g0, x0), dot(g1, x1), dot(g2, x2), dot(g3, x3)));
    }

    kernel void audioOrb(texture2d<float, access::write> out [[texture(0)]],
                         constant OrbParams &p [[buffer(0)]],
                         constant float4 &area [[buffer(1)]],
                         uint2 gid [[thread_position_in_grid]]) {
        // `area`: a região pedida (origem e tamanho); a textura pode ser maior, e o que passa dela não é nosso.
        if (gid.x >= uint(area.z) || gid.y >= uint(area.w) || gid.x >= out.get_width() || gid.y >= out.get_height()) return;
        // O pixel no espaço do Core Image (origem embaixo); a textura começa em cima.
        float2 pos = area.xy + float2(gid.x, area.w - 1.0 - gid.y) + 0.5;
        float2 unit = pos / p.size;          // 0...1 no quadrado do orbe
        float2 c = unit * 2.0 - 1.0;         // -1...1, o centro no meio
        float radius = length(c);
        // Borda suavizada por dentro: o Core Image pede um pixel a mais em volta e estica essa beira para fora, então
        // nada pode vazar do raio 1 (senão aparecem linhas em cruz pelo centro).
        float disc = 1.0 - smoothstep(1.0 - 4.0 / p.size, 1.0, radius);
        if (disc <= 0.0) { out.write(float4(0.0), gid); return; }

        // O relógio do orbe anda 1,4 por segundo; a fala acumulada empurra cada ruído no seu ritmo.
        float t = p.time * 1.4;
        float level = p.voice;
        float talkFast = p.spoken * 28.0, talkSlow = p.spoken * 7.0;

        // A esfera: a imagem é vista por uma lente que estica a borda; a normal da superfície guia a deformação.
        float depth = pow(sqrt(1.0 - clamp(dot(c, c), 0.0, 1.0)), 1.1);
        float2 st = (c * 0.9 / (depth + 1.0) + 1.0) * 0.5;

        // O ruído dobrado: q dobra r, r dobra f; a voz acelera o tempo de r.
        float bend = t * 2.25 + talkFast * 0.25;
        float2 fs = st * 3.25;
        float2 q = float2(fbm(fs), fbm(fs + float2(1.0)));
        float2 r = float2(fbm(fs + q + float2(91.3, 0.55) + 0.15 * bend), fbm(fs + q - float2(45.33, 1.2) + 0.126 * bend));
        float f = fbm(fs + r);
        float fold = mix(0.8, 0.66, clamp(f * f * 2.75, 0.0, 1.0));
        fold = mix(fold, 0.0, clamp(length(q), 0.0, 1.0));
        fold = mix(fold, 1.0, clamp(abs(r.x), 0.0, 1.0));

        // O ruído simplex: o líquido todo ondula devagar; a voz o empurra mais.
        float2 drift = float2(snoise(float3(unit * 0.65, t * 0.125 + talkSlow * 0.1)),
                              snoise(float3(unit * 0.65 + float2(54.0), t * 0.25)));
        drift *= 1.0 + level * 0.27 * 0.25;

        st += c * (fold - 0.5) * 0.8 + drift * 0.2;

        // A superfície balança o tempo todo, como água num copo: duas ondas largas que se cruzam; a voz as faz crescer.
        // Como um copo na mesa: a fala normal (nível ~0,45) é uma batidinha; o grito (perto de 1), a pisada que sacode.
        float knock = level * level, stomp = knock * level;
        float slosh = 0.022 + 0.04 * level + 0.09 * stomp;
        // A voz acelera as ondas somando ao relógio (a fala acumulada), nunca multiplicando: tempo × força faria a onda
        // pular de lugar quando a voz muda, indo e voltando como mola.
        float wave = talkSlow * 0.6;
        st += float2(sin(dot(c, float2(2.3, 1.1)) + t * 1.7 + wave), cos(dot(c, float2(-1.2, 2.6)) + t * 1.3 + wave)) * slosh;
        // E treme com o volume: ondinhas finas e rápidas que crescem muito mais na voz alta.
        st += c * sin(radius * 26.0 - t * 16.0) * (0.01 * knock + 0.03 * stomp);
        st += float2(snoise(float3(unit * 7.0, t * 3.0)), snoise(float3(unit * 7.0 + float2(31.0), t * 3.0)))
            * (0.015 * knock + 0.05 * stomp);

        // A voz sopra no centro (na página deles, uma simulação de fluido): o meio gira e ondas saem para fora. Aqui sem
        // simulação, porque o vídeo pula para qualquer instante: o giro segue a voz e as ondas, a fala acumulada.
        float twist = level * 0.9 * exp(-radius * radius * 2.5);
        float2 around = st - 0.5;
        st = 0.5 + float2(around.x * cos(twist) - around.y * sin(twist), around.x * sin(twist) + around.y * cos(twist));
        st += (c / max(radius, 1e-3)) * sin(radius * 9.0 - talkFast * 0.35) * 0.035 * level * smoothstep(0.05, 0.35, radius);
        float3 rgb = picture(st, p);

        // O anel de brilho que gira em volta quando a pessoa fala.
        float2 ring = c * 0.75;
        float angle = atan2(ring.y, ring.x), distance = length(ring);
        float spin = -t * 0.5 - talkSlow * 0.2;
        ring.x += 1.0 + level * 0.72 * 1.5;
        float n0 = snoise(float3(ring * (0.65 + level * 0.4), spin * 0.5)) * 0.5 + 0.5;
        float shine = cos(angle + spin * 2.0) * 0.5 + 0.5;
        shine *= smoothstep(1.0, mix(0.25, 1.0, n0 * 0.5), distance);
        shine *= pow(smoothstep(0.25, mix(0.25, 1.0, n0 * 0.75), distance), 2.0);
        shine = clamp(pow(shine * min(level * 0.27 * 4.0, 1.0), 3.0), 0.0, 1.0);
        rgb += shine * 0.25;

        rgb = clamp(rgb * 1.15, 0.0, 1.0);  // um pouco mais de luz, como na página deles

        // Volume de bola de vidro: luz de cima à esquerda, sombra embaixo à direita, a borda escurecendo com a curva,
        // um fio de luz no contorno do lado iluminado e um brilho de reflexo. Sem isto, num fundo claro parece um disco.
        float3 normal = float3(c, sqrt(max(1.0 - radius * radius, 0.0)));
        float3 light = normalize(float3(-0.45, 0.55, 0.7));
        float lit = max(dot(normal, light), 0.0);
        rgb *= mix(0.62, 1.06, lit);
        float edge = pow(1.0 - normal.z, 2.5);
        rgb *= 1.0 - 0.35 * edge;
        rgb += edge * 0.35 * smoothstep(0.1, 0.8, dot(normalize(c + 1e-4), normalize(light.xy)));
        float gloss = pow(max(dot(normal, normalize(light + float3(0.0, 0.0, 1.0))), 0.0), 36.0);
        rgb = clamp(rgb + gloss * 0.32, 0.0, 1.0);
        // Granulado de filme parado (como a camada fixa da página deles), neutro e leve: por pixel do orbe, para não
        // tremer quando a bolha se move.
        float grain = fract(sin(dot(floor(unit * p.size), float2(12.9898, 78.233))) * 43758.5453) - 0.5;
        rgb = clamp(rgb + grain * 0.06, 0.0, 1.0);
        // As cores acima são sRGB; o Core Image trabalha em cor linear e converte na saída. Sem isto o orbe sai lavado.
        rgb = select(pow((rgb + 0.055) / 1.055, 2.4), rgb / 12.92, rgb <= 0.04045);
        out.write(float4(rgb * disc, disc), gid);
    }
    """
}
