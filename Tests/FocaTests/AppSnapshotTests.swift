import AppKit
import SwiftUI
import Testing
@testable import Foca

// Desenha as telas da casca do app em PNGs, claro e escuro, para conferir a olho. Só roda com
// FOCA_UI_SNAPSHOTS apontando para uma pasta:
//   FOCA_UI_SNAPSHOTS=/tmp/foca-ui swift test --filter appSnapshots

private let folder = ProcessInfo.processInfo.environment["FOCA_UI_SNAPSHOTS"].map { URL(filePath: $0) }

@MainActor
private func snapshot(_ view: some View, _ name: String, size: CGSize? = nil) async throws {
    let folder = try #require(folder)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for (suffix, appearance) in [("claro", NSAppearance.Name.aqua), ("escuro", .darkAqua)] {
        let host = NSHostingView(rootView: view.background(.windowBackground))
        host.frame.size = size ?? host.fittingSize
        let window = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .seconds(1))
        if size == nil { host.frame.size = host.fittingSize }
        host.layoutSubtreeIfNeeded()
        // O vidro do macOS 26 (glassEffect, .glassProminent) é desenhado pelo servidor de janelas e não aparece aqui.
        let url = folder.appending(path: "\(name)-\(suffix).png")
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: url)
    }
}

@MainActor
@Test(.enabled(if: folder != nil))
func appSnapshots() async throws {
    let model = AppModel()
    try await snapshot(MenuContent(model: model), "menu-parado")
    try await snapshot(PermissionsView(), "permissoes")
    try await snapshot(SettingsView(model: model), "ajustes", size: CGSize(width: 560, height: 640))
    try await snapshot(LibraryView(model: model), "biblioteca", size: CGSize(width: 900, height: 600))
    // Com versão nova à espera: o botão de atualizar na barra lateral (larga e estreita) e no painel do ícone.
    UserDefaults.standard.set("9.9.9", forKey: SettingsKey.fakeUpdate)
    defer { UserDefaults.standard.removeObject(forKey: SettingsKey.fakeUpdate) }
    let updating = AppModel()
    try await snapshot(MenuContent(model: updating), "menu-atualizacao")
    try await snapshot(LibraryView(model: updating), "biblioteca-atualizacao", size: CGSize(width: 900, height: 600))
    try await snapshot(LibraryView(model: updating), "biblioteca-atualizacao-estreita", size: CGSize(width: 700, height: 600))
    try await snapshot(CountdownView(number: 3), "contagem", size: CGSize(width: 400, height: 400))
    try await snapshot(CountdownView(number: nil), "comecando", size: CGSize(width: 400, height: 400))
}

/// O ícone da barra de menus nos dois estados, ampliado e no tamanho real, sobre barra clara e escura.
@MainActor
@Test(.enabled(if: folder != nil))
func iconeDaBarraDeMenus() throws {
    let folder = try #require(folder)
    for (name, appearance, background) in [("claro", NSAppearance.Name.aqua, NSColor(red: 0.62, green: 0.8, blue: 0.98, alpha: 1)),
                                           ("escuro", .darkAqua, NSColor(white: 0.12, alpha: 1))] {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 760, pixelsHigh: 240, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
            background.setFill()
            NSRect(x: 0, y: 0, width: 760, height: 240).fill()
            for (i, lit) in [false, true].enumerated() {
                let image = MenuBarIcon.image(lit: lit)
                // Template sai preto; a barra de menus pinta na cor do texto. Aqui simula isso.
                let tinted = image.isTemplate ? tint(image, NSColor.labelColor) : image
                let x = CGFloat(i)
                let big = CGSize(width: image.size.width * 8, height: image.size.height * 8)
                let real = CGSize(width: image.size.width * 2, height: image.size.height * 2)
                tinted.draw(in: NSRect(origin: CGPoint(x: 20 + x * 200, y: 20), size: big))
                tinted.draw(in: NSRect(origin: CGPoint(x: 520 + x * 60, y: 100), size: real))
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        try rep.representation(using: .png, properties: [:])!.write(to: folder.appending(path: "icone-barra-\(name).png"))
    }
}

@MainActor
private func tint(_ image: NSImage, _ color: NSColor) -> NSImage {
    NSImage(size: image.size, flipped: false) { rect in
        image.draw(in: rect)
        color.set()
        rect.fill(using: .sourceAtop)
        return true
    }
}
