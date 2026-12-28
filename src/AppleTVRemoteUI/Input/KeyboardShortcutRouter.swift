import AppKit
import AppleTVCore
import Foundation
import SwiftUI

/// Actions dispatched by physical MacBook keyboard shortcuts.
public enum KeyboardAction: Equatable, Sendable {
    case direction(HidCommand)
    case select
    case back
    case home(controlCenter: Bool)
    case playPause
    case mute
    case volumeUp
    case volumeDown
    case skipBackward
    case skipForward
    case captionsToggle
    case pasteToTV
    case focusAppSearch
    case rescanDevices
    case toggleDeck
    case toggleMiniMode
    case showCheatSheet
}

/// Pure, testable router mapping physical keyboard input to remote actions.
/// Automatically suppresses single-key shortcuts when any text field has focus.
public enum KeyboardShortcutRouter {
    public static func map(
        keyCode: UInt16,
        characters: String?,
        modifiers: NSEvent.ModifierFlags,
        isTextInputFocused: Bool
    ) -> KeyboardAction? {
        let flags = modifiers.intersection([.command, .shift, .option, .control])
        let char = (characters ?? "").lowercased()

        // Command-modified shortcuts work regardless of text focus (except ⌘V when typing natively in RTI)
        if flags == .command {
            switch char {
            case "l", "f": return .focusAppSearch
            case "r": return .rescanDevices
            case "/": return .showCheatSheet
            case "v": return isTextInputFocused ? nil : .pasteToTV
            default: break
            }
        }

        if flags == [.command, .shift] {
            switch char {
            case "d": return .toggleDeck
            case "m": return .toggleMiniMode
            default: break
            }
        }

        // Suppress all unmodified / single-key navigation shortcuts while typing
        guard !isTextInputFocused else { return nil }

        // Arrow keys, Return, Escape, Backspace
        switch keyCode {
        case 126: return .direction(.up)
        case 125: return .direction(.down)
        case 123: return .direction(.left)
        case 124: return .direction(.right)
        case 36, 76: return .select
        case 53, 51: return .back
        case 49: return .playPause // Space
        default: break
        }

        if flags == .shift && char == "h" {
            return .home(controlCenter: true)
        }
        if char == "?" {
            return .showCheatSheet
        }

        guard flags.isEmpty || flags == .shift else { return nil }

        switch char {
        case "w": return .direction(.up)
        case "s": return .direction(.down)
        case "a": return .direction(.left)
        case "d": return .direction(.right)
        case "h": return .home(controlCenter: false)
        case "k": return .playPause
        case "m": return .mute
        case "+", "=": return .volumeUp
        case "-", "_": return .volumeDown
        case "j", "[": return .skipBackward
        case "l", "]": return .skipForward
        case "c": return .captionsToggle
        default: return nil
        }
    }
}
