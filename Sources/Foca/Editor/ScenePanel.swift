import AVFoundation
import AppKit
import CoreImage
import SwiftUI
import UniformTypeIdentifiers

/// O painel Cena do inspetor: o fundo (imagem, vídeo, cor ou degradê, das galerias da pessoa e do Foca), o espaçamento, o
/// desfoque do fundo, a sombra e o raio do vídeo gravado, a chave "Fundo" e o recorte. Tudo vale para o vídeo
/// inteiro e é o que a exportação também faz (`RenderLayout`, `SceneAssets`).
struct ScenePanel: View {
    let model: EditorModel
    let info: RecordingInfo
    @AppStorage("editor.sceneCrop") private var cropOpen = false
    @State private var tab: SceneTab?  // nil = a aba do fundo atual
    @State private var contents = SceneContents()
    @State private var swatches: [Background: CGImage] = [:]
    @State private var desktop: URL?
    @State private var width: CGFloat = 0
    @State private var editingGradient = false
    @State private var addingColor = false
    @State private var newColor = "#FFFFFF"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var frame: FrameStyle { model.edits.frame }
    private var currentTab: SceneTab { tab ?? SceneTab(frame.background) }

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Space.xl) {
            backgroundSwitch  // primeiro: decide se há fundo antes de escolher qual
                .unavailable(frame.aspect == .vertical && !frame.fillsScreen)  // sem Preencher o fundo sempre aparece
            // Fundo desligado, a galeria trava: o que fica atrás é o papel de parede gravado, que não se troca aqui.
            VStack(alignment: .leading, spacing: 16) {
                tabBar.opacity(frame.hasBackground ? 1 : 0.4)  // as abas apagam como as peças
                gallery
            }
            .disabled(!frame.hasBackground)
            // Fundo desligado (espaçamento 0), desfoque, sombra e raio travam e saem do render, mas guardam o valor: esbarrar
            // no espaçamento ou na chave não apaga nada, e subir o espaçamento os traz de volta.
            VStack(alignment: .leading, spacing: Design.Space.xl) {
                spacing
                VStack(alignment: .leading, spacing: Design.Space.xl) {
                    slider("Desfoque do fundo", \.frame.blur, 0...FrameStyle.maxBlur, step: 0.5, format: .number(1))
                    slider("Sombra", \.frame.shadowStrength, 0...1)
                    radius
                }
                .disabled(!frame.hasBackground)
            }
            if info.kind != .camera { crop }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        // Desfazer, estilo e agente também trocam o fundo: a aba volta a seguir o fundo que vale.
        .onChange(of: frame.background) { tab = nil }
        .task {
            contents = SceneContents.load()
            desktop = MacWallpapers.current(for: model.project)
        }
        .task(id: contents.gradients) {
            let wanted = BackgroundPresets.all.map(\.background) + contents.gradients.map(\.background)
            let missing = wanted.filter { swatches[$0] == nil }
            if !missing.isEmpty { swatches.merge(await renderSwatches(missing)) { $1 } }
        }
        .sheet(isPresented: $editingGradient) {
            GradientEditor(save: { gradient in
                editingGradient = false
                report { try BackgroundGallery.add(gradient) }
                reloadMine()
                apply(gradient.background)
            }, cancel: { editingGradient = false })
        }
    }

    // MARK: Fundo

    private var tabBar: some View {
        HStack(spacing: 8) {
            ForEach(SceneTab.allCases, id: \.self) { item in
                let selected = currentTab == item
                Button {
                    withAnimation(fade) { tab = item }  // trocar de aba nunca troca o fundo
                } label: {
                    Text(item.title)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(selected ? Color.accentColor : .primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(selected ? AnyShapeStyle(Color.accentColor.opacity(0.15)) : AnyShapeStyle(Design.Surface.card),
                                    in: Design.shape(12))
                        .contentShape(Design.shape(12))
                }
                .buttonStyle(.plain)
                .clickable()
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var fade: Animation? { reduceMotion ? nil : .easeInOut(duration: 0.18) }

    private var gallery: some View {
        SceneGallery(tab: currentTab, contents: contents, selected: frame.background, desktop: desktop,
                     desktopWallpaper: model.desktopWallpaper, height: galleryHeight, swatches: swatches, choose: choose,
                     remove: remove, add: add, isSelected: isSelected,
                     // Um que bateu vale sempre; "nenhum" só enquanto ninguém decidiu (duas passadas podem terminar fora de ordem).
                     found: { if $0 != nil || model.desktopWallpaper == nil { model.desktopWallpaper = .some($0) } })
            .id(currentTab)
            .transition(.opacity.animation(fade))
            .packDrop(drop)
            .popover(isPresented: $addingColor, arrowEdge: .bottom) {
                VStack(spacing: Design.Space.sm) {
                    CustomColorPicker(hex: $newColor, editing: { _ in })
                    Button("Adicionar cor") {
                        addingColor = false
                        let hex = newColor
                        report { try BackgroundGallery.add(color: hex) }
                        reloadMine()
                        apply(.color(hex))
                    }
                    .prominentButtonStyle()
                    .clickable()
                    Button("Criar degradê") {
                        addingColor = false
                        editingGradient = true
                    }
                    .buttonStyle(.link)
                    .clickable()
                    .padding(.bottom, Design.Space.md)
                }
            }
    }

    /// A altura da maior aba, cada uma no formato dela (no máximo 256 pt, e rola por dentro), para a galeria não pular ao
    /// trocar de aba. Os 2 pt são o respiro de cima e de baixo da grade.
    private var galleryHeight: CGFloat {
        let desktopShown = WallpaperMatch.showsPhoto(model.desktopWallpaper, desktop: desktop, wallpapers: contents.macWallpapers)
        let tallest = SceneTab.allCases.map { $0.shape.gridHeight(contents.count($0, desktopShown: desktopShown), width: width) }.max() ?? 0
        return min(256, tallest + 2)
    }

    /// Escolhe uma peça da galeria. As da pessoa e o Papel de parede atual viram cópia na gravação: ela continua valendo se a peça sair
    /// da galeria ou se a mesa mudar. Os animados do Mac não (~300 MB cada): o fundo aponta para o arquivo do macOS.
    private func choose(_ background: Background, copy: Bool) {
        guard copy else { return apply(background) }
        let project = model.project
        Task {
            do { apply(try await Self.adopted(background, in: project)) } catch {
                model.report(String(localized: "Não foi possível usar este fundo: \(error.localizedDescription)"))
            }
        }
    }

    @concurrent
    private static func adopted(_ background: Background, in project: Project) async throws -> Background {
        switch background {
        case .image(let url): .image(try project.adopt(url))
        case .video(let url): .video(try project.adopt(url))
        default: background
        }
    }

    private func apply(_ background: Background) {
        model.change { $0.frame.background = background }
        tab = nil
    }

    /// A mesma peça que o fundo escolhido? Imagem e vídeo são cópias no projeto: valem pelo nome e pelo tamanho.
    private func isSelected(_ background: Background) -> Bool {
        switch (frame.background, background) {
        case (.image(let a), .image(let b)):
            // Uma versão do dia ("Big Sur (Noite)") marca o card do papel de parede de onde saiu.
            Self.sameFile(a, b) || MacWallpapers.isWallpaper(b)
                && DayTime.split(variantName: a.deletingPathExtension().lastPathComponent)?.base == b.deletingPathExtension().lastPathComponent
        case (.video(let a), .video(let b)): Self.sameFile(a, b)
        default: frame.background == background
        }
    }

    private static func sameFile(_ a: URL, _ b: URL) -> Bool {
        if a.standardizedFileURL == b.standardizedFileURL { return true }
        guard a.lastPathComponent == b.lastPathComponent else { return false }
        func size(_ url: URL) -> Int? { (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize }
        return size(a) == size(b)
    }

    /// Tira uma peça da galeria; se era a escolhida, o vídeo volta para o Papel de parede atual.
    private func remove(_ background: Background) {
        let wasSelected = isSelected(background)
        report { try BackgroundGallery.remove(background) }
        reloadMine()
        guard wasSelected else { return }
        if let desktop { choose(.image(desktop), copy: true) } else { apply(FrameStyle().background) }
    }

    private func reloadMine() {
        let fresh = SceneContents.load()
        contents.colors = fresh.colors
        contents.gradients = fresh.gradients
        contents.images = fresh.images
        contents.videos = fresh.videos
    }

    private func report(_ body: () throws -> Void) {
        do { try body() } catch { model.report(String(localized: "Não foi possível guardar na galeria: \(error.localizedDescription)")) }
    }

    // MARK: Adicionar

    private func add() {
        switch currentTab {
        case .colors:
            if case .color(let hex) = frame.background { newColor = hex }
            addingColor = true
        case .images: addImage()
        case .videos: addVideo()
        }
    }

    private func addImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        panel.message = String(localized: "Escolha as imagens para o fundo")
        guard Usage.modal(panel.runModal) == .OK else { return }
        storeImages(panel.urls)
    }

    private func storeImages(_ urls: [URL]) {
        // [.image] aceita tipos que o Core Image não lê (SVG): melhor avisar agora que cair calado no fundo de reserva.
        let readable = urls.filter { CIImage(contentsOf: $0) != nil }
        if readable.count < urls.count {
            let names = urls.filter { !readable.contains($0) }.map(\.lastPathComponent).formatted(.list(type: .and))
            model.report(String(localized: "Não foi possível abrir \(names). Escolha PNG, JPEG ou HEIC."))
        }
        store(readable)
    }

    private func addVideo() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie]
        panel.allowsMultipleSelection = true
        panel.message = String(localized: "Escolha os vídeos para o fundo")
        guard Usage.modal(panel.runModal) == .OK else { return }
        storeVideos(panel.urls)
    }

    private func storeVideos(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        Task {
            var readable: [URL] = []
            for url in urls where (try? await AVURLAsset(url: url).loadTracks(withMediaType: .video))?.isEmpty == false {
                readable.append(url)
            }
            if readable.count < urls.count {
                let names = urls.filter { !readable.contains($0) }.map(\.lastPathComponent).formatted(.list(type: .and))
                model.report(String(localized: "Não foi possível abrir \(names). Escolha MOV ou MP4."))
            }
            store(readable)
        }
    }

    /// Arrastar para a galeria, em qualquer aba: imagem vai para Imagens e vídeo para Vídeos, pelo tipo do arquivo (a aba
    /// segue o fundo escolhido); o resto é avisado.
    private func drop(_ urls: [URL]) {
        func type(_ url: URL) -> UTType? { (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType }
        let images = urls.filter { type($0)?.conforms(to: .image) == true }
        let videos = urls.filter { type($0)?.conforms(to: .movie) == true }
        let others = urls.filter { !images.contains($0) && !videos.contains($0) }
        if !others.isEmpty {
            let names = others.map(\.lastPathComponent).formatted(.list(type: .and))
            model.report(String(localized: "Não foi possível usar \(names) como fundo. Arraste imagens (PNG, JPEG, HEIC) ou vídeos (MOV, MP4)."))
        }
        storeImages(images)
        storeVideos(videos)
    }

    /// Copia os arquivos para a galeria (um vídeo pode ser grande: fora da thread principal) e já escolhe o primeiro.
    /// Entram do último ao primeiro: a galeria mostra o mais novo antes, e assim eles ficam na ordem em que foram escolhidos.
    private func store(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        Task {
            var first: Background?
            for url in urls.reversed() {
                do { first = try await Self.stored(url) } catch {
                    model.report(String(localized: "Não foi possível guardar \(url.lastPathComponent) na galeria: \(error.localizedDescription)"))
                }
            }
            reloadMine()
            if let first { choose(first, copy: true) }
        }
    }

    @concurrent
    private static func stored(_ url: URL) async throws -> Background { try BackgroundGallery.add(file: url) }

    // MARK: Espaçamento, desfoque, sombra e raio

    private func gesture(_ editing: Bool) { editing ? model.beginGesture() : model.endGesture() }

    private func slider(_ title: LocalizedStringResource, _ path: WritableKeyPath<Edits, Double>, _ range: ClosedRange<Double>, step: Double = 0.01,
                        format: ValueSlider.Format = .percent) -> some View {
        ValueSlider(title: title, value: model.binding(path), range: range, format: format, step: step, editing: gesture)
    }

    private var spacing: some View {
        VStack(alignment: .leading, spacing: 12) {
            InspectorSwitch(title: "Mesma margem nos 4 lados", isOn: Binding(get: { frame.spacingLinked },
                                                                             set: { on in model.change { $0.linkSpacing(on) } }))
            // Desvinculados, os 4 lados; vinculados, um slider só, e mexer nele iguala os 4.
            if !frame.spacingLinked {
                // Um embaixo do outro: em duas colunas, com o campo do valor, os títulos viravam "Su…" e "Inf…".
                // Superior e inferior vão até 250%: o que passa de 100% é a posição.
                VStack(spacing: 12) {
                    slider("Em cima", \.frame.spacing.top, 0...2.5)
                    slider("Embaixo", \.frame.spacing.bottom, 0...2.5)
                    slider("Esquerda", \.frame.spacing.left, 0...1)
                    slider("Direita", \.frame.spacing.right, 0...1)
                }
            } else {
                ValueSlider(title: "Margem", value: Binding(get: { frame.spacing.average },
                                                                 set: { v in model.change { $0.frame.spacing = Sides(all: v); $0.frame.spacingLinked = true } }),
                            range: 0...1, format: .percent, step: 0.01, editing: gesture)
            }
        }
    }

    private var radius: some View {
        slider("Cantos", \.frame.radius, 0...0.5)
    }

    private var backgroundSwitch: some View {
        InspectorSwitch(title: "Fundo", isOn: Binding(get: { frame.hasBackground },
                                                      set: { on in model.change { $0.showBackground(on) } }))
    }

    // MARK: Recorte

    private var crop: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { cropOpen.toggle() } label: {
                HStack {
                    Text("Recortar").font(.system(size: 12, weight: .medium))
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(cropOpen ? 90 : 0))
                        .animation(Design.snappy(reduceMotion), value: cropOpen)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .clickable()
            .accessibilityValue(cropOpen ? LocalizedStringKey("aberto") : "fechado")
            if cropOpen {
                VStack(spacing: 12) {  // um embaixo do outro, como os lados da margem
                    slider("Em cima", \.frame.crop.top, 0...0.5)
                    slider("Embaixo", \.frame.crop.bottom, 0...0.5)
                    slider("Esquerda", \.frame.crop.left, 0...0.5)
                    slider("Direita", \.frame.crop.right, 0...0.5)
                }
                if !frame.crop.isZero {
                    Button("Redefinir") { model.change { $0.frame.crop = Sides() } }
                        .clickable()
                }
            }
        }
    }
}
