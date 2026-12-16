import Foundation

/// Um evento registrado durante a gravação. Gravado em `events.json` do projeto.
struct InputEvent: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case move, down, up
        case key     // uma tecla apertada; qual foi está em `keyLabel` (ver lá quando falta)
        case caret   // posição do cursor de texto lida pela Acessibilidade
        case cursor  // o formato do cursor mudou; `cursor` é o id em `RecordingInfo.cursors`
    }

    var t: Double  // segundos desde o primeiro frame de `screen.mov`
    var x: Double  // 0...1 dentro da área capturada, origem no canto superior esquerdo
    var y: Double
    var kind: Kind
    var cursor: String? = nil
    var role: String? = nil  // `.down`: papel na Acessibilidade do que estava sob o clique (AXButton…); nil = não se sabe
    var independentPointer: Bool? = nil  // o clique chegou longe do ponteiro do sistema
    var clicks: Int? = nil   // `.down`: 1 no clique simples, 2 no duplo, 3 no triplo
    var keyLabel: String? = nil  // `.key`: a tecla ("K", "a", "↩", "F5"); nil = não se sabe (gravação antiga, entrada segura, tecla repetida)
    var modifiers: String? = nil // `.key` e `.down`: os modificadores ligados na ordem do macOS ("⌃⌥⇧⌘"); nil = nenhum
    /// Tamanho, em fração da área capturada (o lado maior): no `.down`, o do controle sob o clique; no `.caret`, o do card
    /// (folha, diálogo, pop-over) em volta do texto. Nil = não se sabe (gravação antiga, app sem Acessibilidade, sem card).
    var extent: Double? = nil
    /// `.down` com o botão direito ou ⌃: o menu de contexto que abriu. Nil = clique comum, ou menu que não se leu.
    var menu: Menu? = nil

    /// O meio do menu (0…1, como `x` e `y`) e o lado maior dele (como `extent`).
    struct Menu: Codable, Equatable, Sendable {
        var x: Double
        var y: Double
        var extent: Double
    }

    /// Tecla de digitação: ⌘ e ⌃ viram atalho, que não move o cursor de texto nem abre zoom.
    var isTyping: Bool { kind == .key && !(modifiers ?? "").contains { "⌃⌘".contains($0) } }

    /// Dentro da área capturada; fora de 0…1 é outro monitor.
    var isInside: Bool { (0...1).contains(x) && (0...1).contains(y) }
}
