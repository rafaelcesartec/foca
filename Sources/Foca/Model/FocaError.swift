import Foundation

enum FocaError: LocalizedError {
    /// `expected`: a pessoa resolve (permissão, disco cheio, aparelho desconectado), não é falha do Foca. `cause`: o erro do
    /// sistema por trás da mensagem. `file` e `line`: de onde saiu, que é o que `Usage` conta no lugar do texto.
    case message(String, expected: Bool = false, cause: (any Error)? = nil, file: String = #fileID, line: Int = #line)

    var errorDescription: String? {
        switch self {
        case .message(let text, _, _, _, _): text
        }
    }
}
