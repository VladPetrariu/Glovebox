import SwiftUI
import UIKit

/// Whole numbers typed by hand: "148000" shows as "148,000" and reads back as 148000.
enum NumberInput {
    /// Groups the digits in `text` for the user's locale, keeping at most `maxDigits`.
    static func format(_ text: String, maxDigits: Int = 7) -> String {
        value(text, maxDigits: maxDigits)?.formatted() ?? ""
    }

    /// The number the digits in `text` spell, ignoring separators. Accepts any script's
    /// digits, because some locales format numbers with their own.
    static func value(_ text: String, maxDigits: Int = 7) -> Int? {
        let digits = text.compactMap(\.digitValue).prefix(maxDigits)
        guard !digits.isEmpty else { return nil }
        return digits.reduce(0) { $0 * 10 + $1 }
    }
}

extension Character {
    /// 0 through 9 for a decimal digit in any script, nil for anything else.
    var digitValue: Int? {
        guard let value = wholeNumberValue, (0...9).contains(value) else { return nil }
        return value
    }
}

/// A whole-number field that groups digits as you type ("148,000").
///
/// The first version reformatted a SwiftUI `TextField` from `onChange`. In testing,
/// typing "148000" saved "14,800": a keystroke that arrived before the reformatted
/// text was written back got overwritten. Here the formatting runs inside UIKit's own
/// edit callback, so the field never holds an unformatted value and no keystroke is lost.
struct GroupedNumberField: UIViewRepresentable {
    enum Style {
        /// The big number on the odometer screens.
        case large
        /// A value at the trailing end of a form row.
        case inline
    }

    @Binding var text: String
    var placeholder = "0"
    var style: Style = .inline
    var focusOnAppear = false

    /// The font the field draws with, matching the app's rounded type.
    static func font(for style: Style) -> UIFont {
        switch style {
        case .large: rounded(.systemFont(ofSize: 44, weight: .bold))
        case .inline: UIFontMetrics(forTextStyle: .body).scaledFont(for: rounded(.systemFont(ofSize: 17)))
        }
    }

    private static func rounded(_ font: UIFont) -> UIFont {
        guard let descriptor = font.fontDescriptor.withDesign(.rounded) else { return font }
        return UIFont(descriptor: descriptor, size: font.pointSize)
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        field.keyboardType = .numberPad
        field.placeholder = placeholder
        field.text = text
        field.font = Self.font(for: style)
        field.adjustsFontForContentSizeCategory = style == .inline
        field.textAlignment = style == .inline ? .right : .natural
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.setContentHuggingPriority(.required, for: .vertical)
        if focusOnAppear {
            DispatchQueue.main.async { field.becomeFirstResponder() }
        }
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.text = $text
        if field.text != text { field.text = text }
    }

    /// Lines a SwiftUI label up with the number's baseline, which SwiftUI can't see
    /// inside a UIKit view.
    func alignedToTextBaseline() -> some View {
        let descender = Self.font(for: style).descender
        return alignmentGuide(.firstTextBaseline) { $0[.bottom] + descender }
            .alignmentGuide(.lastTextBaseline) { $0[.bottom] + descender }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var text: Binding<String>

        init(text: Binding<String>) { self.text = text }

        func textField(_ field: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
            let current = field.text ?? ""
            guard let bounds = Range(range, in: current) else { return false }
            var proposed = current.replacingCharacters(in: bounds, with: string)
            var caret = current.distance(from: current.startIndex, to: bounds.lowerBound) + string.count

            // Backspace on a separator removes the digit before it, as people expect.
            if string.isEmpty, !bounds.isEmpty, !current[bounds].contains(where: { $0.digitValue != nil }),
               let digit = current[..<bounds.lowerBound].lastIndex(where: { $0.digitValue != nil }) {
                proposed = current.replacingCharacters(in: digit..<bounds.upperBound, with: "")
                caret = current.distance(from: current.startIndex, to: digit)
            }

            let digitsAfterCaret = proposed.dropFirst(caret).filter { $0.digitValue != nil }.count
            let formatted = NumberInput.format(proposed)
            field.text = formatted
            text.wrappedValue = formatted
            placeCaret(in: field, digitsAfter: digitsAfterCaret)
            return false
        }

        /// Puts the caret back in front of the same digits it was in front of before
        /// separators moved around.
        private func placeCaret(in field: UITextField, digitsAfter count: Int) {
            let text = field.text ?? ""
            var index = text.endIndex
            var remaining = count
            while remaining > 0, index > text.startIndex {
                index = text.index(before: index)
                if text[index].digitValue != nil { remaining -= 1 }
            }
            let offset = text.utf16.distance(from: text.startIndex, to: index)
            if let position = field.position(from: field.beginningOfDocument, offset: offset) {
                field.selectedTextRange = field.textRange(from: position, to: position)
            }
        }
    }
}
