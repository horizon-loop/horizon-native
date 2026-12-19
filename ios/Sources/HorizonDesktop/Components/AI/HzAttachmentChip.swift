#if os(macOS)
import CoreText
import HorizonCore
import SwiftUI

/// A file, image or symbol attached to a message (web `Attachment`): its id, display name, kind (from the name when
/// nil), and a token count or a size label (the count wins when both are set). `url` is the file on disk when the
/// user picked or dropped one in `HzPromptComposer`, so the app can read what was attached; nil for mentions and
/// attachments the app builds itself.
public struct HzAttachment: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let kind: HzFileKind?
    public let size: String?
    public let tokens: Int?
    public let url: URL?

    public init(id: String, name: String, kind: HzFileKind? = nil, size: String? = nil, tokens: Int? = nil,
                url: URL? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.size = size
        self.tokens = tokens
        self.url = url
    }

    /// `file` as an attachment: its name, kind, size and the URL itself; nil for folders and anything that isn't a
    /// readable regular file.
    public static func file(_ file: URL) -> HzAttachment? {
        guard file.isFileURL,
              let values = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]),
              values.isRegularFile == true else { return nil }
        let size = values.fileSize ?? 0
        let stamp = Int((values.contentModificationDate?.timeIntervalSince1970 ?? 0) * 1000)
        return HzAttachment(id: "\(file.lastPathComponent)-\(size)-\(stamp)", name: file.lastPathComponent,
                            kind: HzFileKind.from(name: file.lastPathComponent),
                            size: HzPromptComposer<EmptyView>.formatSize(size), url: file)
    }

    /// The kind drawn by the chip: `kind`, else the one the name implies (web `fileKindFromName`).
    public var resolvedKind: HzFileKind { kind ?? HzFileKind.from(name: name) }

    /// The trailing figure: the compact token count, else the size label.
    public var detail: String? { tokens.map(hzFormatTokens) ?? size }
}

/// Compact token counts (web `formatTokens`): 840, 1.2k, 84.2k, 200k, 1.24M.
public func hzFormatTokens(_ n: Int) -> String {
    let value = Double(n)
    if abs(value) < 1000 { return String(n) }
    let k = (value / 100).rounded() / 10
    if abs(k) < 1000 { return "\(hzTrimmedDecimal(k))k" }
    return "\(hzTrimmedDecimal((value / 10_000).rounded() / 100))M"
}

/// A number as JavaScript prints it after `+x.toFixed(n)`: no trailing zeros, no trailing point.
private func hzTrimmedDecimal(_ value: Double) -> String {
    value == value.rounded() ? String(Int(value)) : String(value)
}

/// One attachment (web `AttachmentChip`): a 24 tall keycap chip (key radius 8) holding the file icon, the name (sm,
/// truncated, at most 224 wide overall), the token count or size (subtle, tabular); 6 apart, 8 sideways. With
/// `onRemove` it ends in a 16 round remove button (12 ×, subtle, ink on hover) and keeps 4 on its trailing side.
public struct HzAttachmentChip: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let attachment: HzAttachment
    let onRemove: (() -> Void)?
    let isDisabled: Bool
    @Environment(\.hzDesktopTheme) private var theme

    public init(_ attachment: HzAttachment, onRemove: (() -> Void)? = nil, isDisabled: Bool = false) {
        self.attachment = attachment
        self.onRemove = onRemove
        self.isDisabled = isDisabled
    }

    private var text: HzDesktopTextStyle { HzDesktopTextStyle(hz.type.sm) }
    /// Names wider than this may need the 224 cap: they lay out as truncating text instead of at their exact advance.
    private static let longName: CGFloat = 150

    public var body: some View {
        HStack(spacing: hz(T.Space.s6)) {
            HzFileIcon(attachment.resolvedKind)
            let nameWidth = text.width(of: attachment.name)
            if nameWidth <= Self.longName {
                // Chrome's fractional advance (a Text rounds its width up, and a row of chips drifts and wraps).
                Text(attachment.name).hzFont(text).lineLimit(1).hzExactWidth(nameWidth)
            } else {
                Text(attachment.name).hzFont(text).lineLimit(1).truncationMode(.tail)
            }
            if let detail = attachment.detail {
                Text(detail)
                    // hz-tabular: tabular figures (the Text's own font wins over the style's).
                    .font(HzFontRegistry.font(postScriptName: text.postScriptName, size: text.size,
                                              features: ["tnum"]))
                    .hzFont(text)
                    .foregroundStyle(theme.colors.fgSubtle)
                    .hzExactWidth(hzTabularWidth(detail, style: text))
            }
            if let onRemove { removeButton(onRemove) }
        }
        .foregroundStyle(theme.colors.fg)
        .hzAuditTag("chip.content")
        .padding(.leading, hz(T.Space.s8))
        .padding(.trailing, onRemove == nil ? hz(T.Space.s8) : hz(T.Space.s4))
        .frame(height: hz(24))
        .frame(maxWidth: hz(224), alignment: .leading) // web: max-w-56
        .fixedSize(horizontal: true, vertical: false)
        .hzRaisedHighlight(in: RoundedRectangle(cornerRadius: hz.radius.key))
        .hzAuditTag("chip", radius: hz.radius.key)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(attachment.detail.map { "\(attachment.name), \($0)" } ?? attachment.name)
    }

    private func removeButton(_ remove: @escaping () -> Void) -> some View {
        HzPressable(isEnabled: !isDisabled, action: remove) { interaction in
            HzIconView(.close, size: 12)
                .foregroundStyle(interaction.isHovered ? theme.colors.fg : theme.colors.fgSubtle)
                .frame(width: hz(16), height: hz(16))
                .contentShape(Circle())
                .hzFocusRing(interaction.isFocused, in: Circle())
                .hzDisabledLook(!interaction.isEnabled)
        }
        .accessibilityLabel("Remove \(attachment.name)")
        .hzAuditTag("chip.remove")
    }
}

/// The advance of one line of `text` in `style` with tabular figures (`hz-tabular`), unrounded.
func hzTabularWidth(_ text: String, style: HzDesktopTextStyle) -> CGFloat {
    HzDesktopFonts.register()
    let feature: [String: Any] = [kCTFontOpenTypeFeatureTag as String: "tnum", kCTFontOpenTypeFeatureValue as String: 1]
    let descriptor = CTFontDescriptorCreateWithAttributes([
        kCTFontNameAttribute: style.postScriptName, kCTFontFeatureSettingsAttribute: [feature],
    ] as CFDictionary)
    let font = CTFontCreateWithFontDescriptor(descriptor, style.size, nil)
    let line = CTLineCreateWithAttributedString(NSAttributedString(
        string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
    return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)) + style.tracking * style.size * CGFloat(text.count)
}
#endif
