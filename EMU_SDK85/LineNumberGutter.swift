import UIKit

// Line numbers for a UITextView, drawn in a sibling view to its left. Each
// source line gets one number, on its first row when it wraps; the
// assembler's messages count lines the same way.
//
// Uses TextKit 1 (the text view's layoutManager), so the text view must be
// created with `UITextView(usingTextLayoutManager: false)`.
final class LineNumberGutter: UIView {
    weak var textView: UITextView?

    static let width: CGFloat = 46
    private let font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .secondarySystemBackground
        contentMode = .redraw
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func draw(_ rect: CGRect) {
        guard let textView else { return }
        let layoutManager = textView.layoutManager
        let container = textView.textContainer
        let text = textView.text as NSString
        let inset = textView.textContainerInset
        let scrollY = textView.contentOffset.y

        // The separator between gutter and text.
        UIColor.separator.setFill()
        UIRectFill(CGRect(x: bounds.width - 1, y: 0, width: 1, height: bounds.height))

        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor.secondaryLabel,
        ]
        func drawNumber(_ number: Int, baseline: CGFloat) {
            let label = "\(number)" as NSString
            let size = label.size(withAttributes: attributes)
            label.draw(at: CGPoint(x: bounds.width - 6 - size.width,
                                   y: baseline - font.ascender),
                       withAttributes: attributes)
        }

        // Rows on screen, in text container coordinates.
        let visible = CGRect(x: 0, y: scrollY - inset.top,
                             width: container.size.width, height: bounds.height)
        let glyphs = layoutManager.glyphRange(forBoundingRect: visible, in: container)

        // Number of the first paragraph on screen: newlines before it.
        let firstCharacter = layoutManager.characterIndexForGlyph(at: glyphs.location)
        let firstParagraph = text.paragraphRange(
            for: NSRange(location: min(firstCharacter, text.length), length: 0)).location
        var number = 1 + text.substring(to: firstParagraph).utf16.filter { $0 == 10 }.count

        if glyphs.length > 0 {
            layoutManager.enumerateLineFragments(forGlyphRange: glyphs) { fragment, _, _, range, _ in
                let start = layoutManager.characterIndexForGlyph(at: range.location)
                let paragraph = text.paragraphRange(for: NSRange(location: start, length: 0)).location
                guard start == paragraph else { return }    // a wrapped continuation row
                if paragraph > firstParagraph { number += 1 }
                let baseline = fragment.minY
                    + layoutManager.location(forGlyphAt: range.location).y
                    + inset.top - scrollY
                drawNumber(number, baseline: baseline)
            }
        }

        // The empty last line after a final newline has no glyphs.
        let extra = layoutManager.extraLineFragmentRect
        if !extra.isEmpty {
            let total = 1 + text.substring(to: text.length).utf16.filter { $0 == 10 }.count
            let ascender = textView.font?.ascender ?? font.ascender
            let baseline = extra.minY + ascender + inset.top - scrollY
            if baseline > 0, baseline < bounds.height + font.lineHeight {
                drawNumber(total, baseline: baseline)
            }
        }
    }
}
