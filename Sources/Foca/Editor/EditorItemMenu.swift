import AppKit
import SwiftUI

/// Uma linha do menu de botão direito de um item da linha do tempo. A lista sai de `entries`, pura; o `NSMenu`, de
/// `EditorModel.contextMenu`, que chama as mesmas funções do painel do item no inspetor.
enum ItemMenuEntry: Equatable {
    case options
    case editText
    case split
    case trimStart  // apagar o trecho antes da agulha
    case trimEnd
    case splitCaption
    case joinCaption
    case duplicate
    case marker  // na agulha, como o M
    case speed(Double)  // a do trecho clicado, com a marca
    case sources([Edits.Source: Bool])  // as fontes desta gravação: ligada só se vale em todos os trechos
    case transition(before: TimeRange.Transition?, after: TimeRange.Transition?)  // nil: aquele lado não é emenda
    case followTrack
    case scale(Double)
    case focus
    case delete(count: Int)

    static let scales = [1.25, 1.5, 2, 3, 4]

    /// O que o botão direito em `item` oferece agora. Com o item numa seleção de vários, velocidade, fontes, seguir o
    /// vídeo e apagar valem para todos, o marcador segue na agulha, e dividir, apagar até a agulha, juntar e duplicar saem (como no painel). Só aparece o que dá para fazer.
    static func entries(for item: EditorSelection, edits: Edits, selected: Set<EditorSelection>, playhead: Double,
                        sources: [Edits.Source], hasCamera: Bool) -> [ItemMenuEntry] {
        let many = selected.count > 1 && selected.contains(item)
        let delete = ItemMenuEntry.delete(count: many ? selected.count : 1)
        var copy = edits  // dividir de mentira: a mesma regra que o ⌘B usa decide se o item aparece
        switch item {
        case .clip(let i) where edits.keep.indices.contains(i):
            let targets = selected.contains(item) ? EditorSelection.clips(selected, count: edits.keep.count) : [i]
            var list: [ItemMenuEntry] = [.options]
            if targets.count == 1 {
                if edits.clipIndex(atEdited: playhead) == i, copy.split(atEdited: playhead) {
                    list += [.split, .trimStart, .trimEnd]  // a mesma regra: longe das pontas do trecho
                }
                list.append(.duplicate)
            }
            list.append(.marker)
            list.append(.speed(edits.keep[i].speed))
            let on = Dictionary(uniqueKeysWithValues: sources.map { source in
                (source, targets.allSatisfy { edits.sourceOn(source, clip: $0, hasCamera: hasCamera) })
            })
            if !on.isEmpty { list.append(.sources(on)) }
            let before = edits.startsAtSeam(i) ? edits.keep[i].transition : nil
            let after = edits.startsAtSeam(i + 1) ? edits.keep[i + 1].transition : nil
            if before != nil || after != nil { list.append(.transition(before: before, after: after)) }
            if targets.contains(where: { edits.keep[$0].hasOwnChoices }) { list.append(.followTrack) }
            if many || edits.keep.count >= 2 { list.append(delete) }
            return list
        case .zoom(let i) where edits.zoom.indices.contains(i):
            return [.options, .scale(edits.zoom[i].scale), .focus, .duplicate, delete]
        case .caption(let i) where (edits.captions.flatMap { $0.tracks[$0.language] } ?? []).indices.contains(i):
            let source = Timeline(keep: edits.keep).sourceTime(playhead)
            return [.editText, .options] + (!many && edits.captionSplittable(i, at: source) ? [.splitCaption] : [])
                + (!many && edits.captionJoinTarget(i) != nil ? [.joinCaption] : []) + [.duplicate, delete]
        case .media(let kind, let i) where edits[keyPath: kind.clips].indices.contains(i):
            return copy.splitMedia(kind, i, at: playhead) != nil ? [.options, .split, .duplicate, delete] : [.options, .duplicate, delete]
        default:
            return []
        }
    }
}

extension EditorModel {
    /// O menu de botão direito de `item`, montado na hora do clique: com a seleção e a agulha de agora. Nil quando o item
    /// já não existe.
    func contextMenu(for item: EditorSelection) -> NSMenu? {
        let entries = ItemMenuEntry.entries(for: item, edits: edits, selected: selected, playhead: clock.time,
                                            sources: availableSources, hasCamera: info?.hasCamera == true)
        guard !entries.isEmpty else { return nil }
        let menu = NSMenu()
        for (n, entry) in entries.enumerated() {
            if n > 0, entry.group != entries[n - 1].group { menu.addItem(.separator()) }
            menu.addItem(menuItem(entry, item: item))
        }
        return menu
    }

    private func menuItem(_ entry: ItemMenuEntry, item: EditorSelection) -> NSMenuItem {
        let clip = if case .clip(let i) = item { i } else { 0 }
        let shortcut = entry.shortcut
        switch entry {
        case .options:
            return MenuAction(String(localized: "Opções…"), shortcut: shortcut) { self.openOptions(item) }
        case .editText:
            return MenuAction(String(localized: "Editar texto")) { self.openOptions(item, editing: true) }
        case .split:
            let target = SplitTarget.of(selection: item, range: nil, edits: edits, at: clock.time)
            return MenuAction(String(localized: target.title), shortcut: shortcut) {
                if case .media = item { self.selection = item }  // ⌘B divide o áudio escolhido; sem ele, o vídeo
                self.splitAtPlayhead()
            }
        case .trimStart, .trimEnd:
            let keepAfter = entry == .trimStart
            return MenuAction(String(localized: keepAfter ? EditorShortcut.trimStart.title : EditorShortcut.trimEnd.title), shortcut: shortcut) {
                self.trimAtPlayhead(keepAfter: keepAfter)
            }
        case .splitCaption:
            return MenuAction(String(localized: "Dividir frase"), shortcut: shortcut) { if case .caption(let i) = item { self.splitCaption(i) } }
        case .joinCaption:
            return MenuAction(String(localized: "Juntar com a próxima")) { if case .caption(let i) = item { self.joinCaption(i) } }
        case .duplicate:
            // O ⌘D vale para trecho, zoom, frase e áudio: o botão direito oferece o mesmo, no clicado ou nos escolhidos.
            return MenuAction(String(localized: "Duplicar"), shortcut: shortcut) { self.contextClick(item); self.duplicateSelection() }
        case .marker:
            // O rótulo diz onde: o clique foi num ponto da faixa, mas o marcador vai na agulha, que é onde se vê o quadro.
            let exists = edits.editedMarker(near: clock.time, tolerance: frameDuration / 2) != nil
            return MenuAction(exists ? String(localized: "Remover marcador da agulha") : String(localized: "Adicionar marcador na agulha"),
                              shortcut: shortcut) { self.toggleMarker() }
        case .speed(let current):
            return submenu(String(localized: "Velocidade"), TimeRange.speeds.map { speed in
                MenuAction(formatSpeed(speed), checked: speed == current) { self.setSpeed(speed, clips: self.clipTargets(clip)) }
            })
        case .sources(let on):
            let targets = clipTargets(clip)
            return submenu(targets.count > 1 ? String(localized: "Nestes trechos") : String(localized: "Neste trecho"),
                           Edits.Source.allCases.compactMap { source in
                on[source].map { shown in
                    MenuAction(String(localized: source.title), checked: shown) { self.setSource(source, clips: targets, on: !shown) }
                }
            })
        case .transition(let before, let after):
            func side(_ title: String, _ current: TimeRange.Transition?, clip: Int) -> [NSMenuItem] {
                guard let current else { return [] }
                return [NSMenuItem.sectionHeader(title: title)] + TimeRange.Transition.allCases.map { transition in
                    MenuAction(String(localized: transition.title), checked: transition == current) { self.setTransition(transition, clip: clip) }
                }
            }
            return submenu(String(localized: "Transição"),
                           side(String(localized: "Antes"), before, clip: clip) + side(String(localized: "Depois"), after, clip: clip + 1))
        case .followTrack:
            return MenuAction(String(localized: "Seguir o vídeo")) { self.followTrack(clips: self.clipTargets(clip)) }
        case .scale(let current):
            let zooms = targets(of: item).compactMap(\.index)  // numa seleção de zooms, todos
            return submenu(String(localized: "Ampliação"), ItemMenuEntry.scales.map { scale in
                MenuAction(formatSpeed(scale), checked: abs(scale - current) < 0.001) {
                    self.change { edits in for z in zooms { edits.setZoomScale(scale, zoom: z) } }
                }
            })
        case .focus:
            return MenuAction(String(localized: "Escolher foco")) { self.selection = item; self.pickingFocus = true }
        case .delete(let count):
            return MenuAction(count > 1 ? String(localized: "Apagar \(count) itens") : String(localized: "Apagar"), shortcut: shortcut) { self.deleteFromItem(item) }
        }
    }

    private func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = NSMenu(title: title)
        items.forEach { item.submenu?.addItem($0) }
        return item
    }
}

private extension ItemMenuEntry {
    /// Uma linha separa os grupos: abrir, cortar, ajustar e apagar.
    var group: Int {
        switch self {
        case .options, .editText: 0
        case .split, .trimStart, .trimEnd, .splitCaption, .joinCaption, .duplicate, .marker: 1
        case .speed, .sources, .transition, .followTrack, .scale, .focus: 2
        case .delete: 3
        }
    }
}

/// Item de `NSMenu` que roda uma função. Com `shortcut`, mostra a tecla ao lado, como no menu Vídeo: num menu de botão
/// direito ela só aparece (quem age é o atalho do menu Vídeo), e é assim que a pessoa descobre o Q e o W.
final class MenuAction: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, checked: Bool = false, shortcut: EditorShortcut? = nil, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(runAction), keyEquivalent: "")
        target = self
        state = checked ? .on : .off
        if let key = shortcut?.menuKey { (keyEquivalent, keyEquivalentModifierMask) = key }
    }

    required init(coder: NSCoder) { fatalError("só por código") }

    @objc private func runAction() { run() }
}

extension EditorShortcut {
    /// A tecla e os modificadores do atalho como o `NSMenuItem` os quer: letra minúscula (maiúscula pediria ⇧), máscara
    /// sempre dada (sem ela o item nasce com ⌘) e o ⌫ como U+0008 (o U+007F da SwiftUI desenha ⌦).
    var menuKey: (key: String, modifiers: NSEvent.ModifierFlags) {
        let character = shortcut.key.character
        let key = character == KeyEquivalent.delete.character ? "\u{8}" : String(character).lowercased()
        let pairs: [(EventModifiers, NSEvent.ModifierFlags)] = [(.command, .command), (.shift, .shift), (.option, .option), (.control, .control)]
        return (key, NSEvent.ModifierFlags(pairs.filter { shortcut.modifiers.contains($0.0) }.map(\.1)))
    }
}

extension ItemMenuEntry {
    /// O atalho que faz a mesma coisa, para o menu mostrar.
    var shortcut: EditorShortcut? {
        switch self {
        case .options: .itemOptions
        case .split, .splitCaption: .split  // ⌘B divide a frase escolhida com a agulha dentro dela
        case .trimStart: .trimStart
        case .trimEnd: .trimEnd
        case .duplicate: .duplicateClip
        case .marker: .marker
        case .delete: .delete
        default: nil
        }
    }
}
