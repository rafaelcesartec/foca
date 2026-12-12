import AppKit
import SwiftUI

extension View {
    /// Mão apontando: tudo que se clica (botão, peça de escolha, seletor, slider). Desabilitado, fica a seta.
    func clickable() -> some View { cursor(.pointingHand) }

    /// Mão aberta no que se pega e arrasta; segurando, ela fecha até soltar, mesmo com o mouse fora do item.
    func grabbable(dragging: Bool = false) -> some View { cursor(dragging ? .closedHand : .openHand) }

    /// A mão só com `when`: um bloco estreito demais fica sem a marca dele (e sem a vista de AppKit que ela custa). Só a
    /// marca entra e sai: a vista continua a mesma e um gesto no meio não se perde.
    func grabbable(dragging: Bool, when shown: Bool) -> some View {
        modifier(CursorModifier(cursor: dragging ? .closedHand : .openHand, shown: shown))
    }

    /// O cursor só com `when`, como `grabbable(dragging:when:)`.
    func cursor(_ cursor: NSCursor, when shown: Bool) -> some View { modifier(CursorModifier(cursor: cursor, shown: shown)) }

    /// O cursor sobre esta vista. A vista só marca o lugar; quem declara o cursor ao sistema é a `CursorLayer` da janela,
    /// uma vista de AppKit por cima e fora do SwiftUI. Dentro da janela do SwiftUI, no macOS 27, todo movimento do mouse
    /// devolvia o cursor à seta, qualquer que fosse o jeito de pôr (`pointerStyle`, área de cursor, `set`): piscava. Fora
    /// dele, a área de cursor fica firme, como numa janela só de AppKit.
    /// Num bloco posto com `.offset`, use antes dele: a marca do AppKit não acompanha um deslocamento aplicado depois.
    func cursor(_ cursor: NSCursor) -> some View { modifier(CursorModifier(cursor: cursor)) }
}

private struct CursorModifier: ViewModifier {
    let cursor: NSCursor
    var shown = true
    @Environment(\.isEnabled) private var isEnabled

    // Atrás do conteúdo: a ordem das marcas segue a do desenho, e a de um item fica acima da da faixa que o contém.
    // Desabilitado, a seta: não deixa a mão de quem está embaixo aparecer.
    func body(content: Content) -> some View {
        content.background { if shown { CursorMark(cursor: isEnabled ? cursor : .arrow) } }
    }
}

private struct CursorMark: NSViewRepresentable {
    let cursor: NSCursor

    func makeNSView(context: Context) -> MarkView { MarkView() }

    func updateNSView(_ view: MarkView, context: Context) {
        guard view.cursor !== cursor else { return }
        view.cursor = cursor
        view.changed()
    }
}

/// Só marca o lugar e o cursor: não pega cliques e não põe cursor.
private final class MarkView: NSView {
    var cursor: NSCursor = .arrow

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// A parte da marca que aparece: dentro dela mesma. O `visibleRect` sozinho podia devolver bem mais que a vista (desde
    /// o macOS 14 as vistas não recortam as filhas), e uma peça pequena marcava a janela inteira.
    var shownRect: NSRect { visibleRect.intersection(bounds) }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        changed()
    }

    override func setFrameOrigin(_ origin: NSPoint) {
        super.setFrameOrigin(origin)
        changed()
    }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        changed()
    }

    func changed() {
        guard let window else { return }
        CursorLayer.of(window)?.refresh()
    }
}

/// A camada de cursor de uma janela: por cima do conteúdo, fora do SwiftUI e sem pegar cliques. Junta as marcas e
/// declara as áreas de cursor; onde duas se cobrem, vale a de cima. Segurando uma mão aberta, fecha até soltar.
private final class CursorLayer: NSView {
    private static var monitor: Any?
    private var pressed = false

    /// A da janela; cria na primeira marca.
    static func of(_ window: NSWindow) -> CursorLayer? {
        guard let content = window.contentView, let frame = content.superview else { return nil }
        if let layer = frame.subviews.lazy.compactMap({ $0 as? CursorLayer }).first { return layer }
        let layer = CursorLayer(frame: content.frame)
        layer.autoresizingMask = [.width, .height]
        frame.addSubview(layer, positioned: .above, relativeTo: content)
        watchMouse()
        return layer
    }

    // O aviso de troca de cursor o AppKit entrega à vista sob o mouse: para ele, é esta, que responde pelas marcas. Senão
    // ia para o SwiftUI, que põe a seta. Cliques, arrastos, rolagem e hover seguem para o conteúdo embaixo.
    override func hitTest(_ point: NSPoint) -> NSView? {
        NSApp.currentEvent?.type == .cursorUpdate && frame.contains(point) ? self : nil
    }

    override func cursorUpdate(with event: NSEvent) {
        guard !pressed else { return }
        (cursor(at: convert(event.locationInWindow, from: nil)) ?? .arrow).set()
    }

    private var refreshing = false

    /// Refaz as áreas, uma vez por volta do laço. Pela janela inteira: fora do conteúdo dela, o pedido só para esta vista
    /// (`invalidateCursorRects(for:)`) era ignorado e as áreas nunca saíam.
    func refresh() {
        guard !pressed, !refreshing else { return }
        refreshing = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            refreshing = false
            if !pressed { window?.resetCursorRects() }
        }
    }

    override func resetCursorRects() {
        guard let content = window?.contentView else { return }
        var marks: [MarkView] = []
        Self.collect(content, into: &marks)
        let areas = marks.compactMap { mark -> (NSRect, NSCursor)? in
            guard !mark.isHiddenOrHasHiddenAncestor else { return nil }
            let rect = convert(mark.shownRect, from: mark)
            return rect.isEmpty ? nil : (rect, mark.cursor)
        }
        for (rect, cursor) in CursorAreas.visible(areas) { addCursorRect(rect, cursor: cursor) }
    }

    /// As marcas na ordem do desenho: a última fica por cima.
    private static func collect(_ view: NSView, into marks: inout [MarkView]) {
        for subview in view.subviews {
            if let mark = subview as? MarkView { marks.append(mark) } else { collect(subview, into: &marks) }
        }
    }

    /// O cursor que a camada declara sob o ponto (coordenadas da camada).
    private func cursor(at point: NSPoint) -> NSCursor? {
        guard let content = window?.contentView else { return nil }
        var marks: [MarkView] = []
        Self.collect(content, into: &marks)
        return marks.last { !$0.isHiddenOrHasHiddenAncestor && convert($0.shownRect, from: $0).contains(point) }?.cursor
    }

    /// Segurar, rolar e soltar: o que a área de cursor sozinha não cobre.
    private static func watchMouse() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .scrollWheel, .mouseMoved]) { event in
            MainActor.assumeIsolated {
                guard let window = event.window, let layer = window.contentView?.superview?.subviews
                    .lazy.compactMap({ $0 as? CursorLayer }).first else { return }
                layer.handle(event)
            }
            return event
        }
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown where cursor(at: convert(event.locationInWindow, from: nil)) == .openHand:
            // Segurando, as áreas param: a que o mouse cruza no arrasto não troca a mão fechada.
            pressed = true
            window?.disableCursorRects()
            NSCursor.closedHand.set()
        case .leftMouseUp where pressed:
            release()
        case .mouseMoved where pressed && NSEvent.pressedMouseButtons & 1 == 0:
            release()  // o soltar foi para um menu ou outra janela
        case .scrollWheel:
            DispatchQueue.main.async { self.refresh() }  // o conteúdo andou sob o mouse parado
        default:
            break
        }
    }

    private func release() {
        pressed = false
        window?.enableCursorRects()
        refresh()
    }
}

/// As áreas de cursor como o sistema deve vê-las: onde se cobrem, só a de cima, recortando as de baixo.
enum CursorAreas {
    /// `areas` na ordem do desenho (a última por cima). Devolve pedaços que não se cobrem.
    static func visible(_ areas: [(NSRect, NSCursor)]) -> [(NSRect, NSCursor)] {
        var covered: [NSRect] = []
        var result: [(NSRect, NSCursor)] = []
        for (rect, cursor) in areas.reversed() {
            var pieces = [rect]
            for top in covered { pieces = pieces.flatMap { subtract(top, from: $0) } }
            result += pieces.map { ($0, cursor) }
            covered.append(rect)
        }
        return result
    }

    /// `rect` sem a parte coberta por `top`: até quatro pedaços.
    static func subtract(_ top: NSRect, from rect: NSRect) -> [NSRect] {
        let cut = rect.intersection(top)
        guard !cut.isEmpty else { return [rect] }
        return [NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: cut.minY - rect.minY),
                NSRect(x: rect.minX, y: cut.maxY, width: rect.width, height: rect.maxY - cut.maxY),
                NSRect(x: rect.minX, y: cut.minY, width: cut.minX - rect.minX, height: cut.height),
                NSRect(x: cut.maxX, y: cut.minY, width: rect.maxX - cut.maxX, height: cut.height)]
            .filter { $0.width > 0 && $0.height > 0 }
    }
}
