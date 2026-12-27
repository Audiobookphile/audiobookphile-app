import SwiftUI

/// Sheet listing the sibling books of a collapsed multi-part card
/// (discs / volumes / parts / series). Tapping a part loads that book.
public struct BookPartsSheet: View {
    public let title: String
    public let parts: [CollapsedGroupItem]
    public let onSelect: (CollapsedGroupItem) -> Void

    public init(title: String, parts: [CollapsedGroupItem], onSelect: @escaping (CollapsedGroupItem) -> Void) {
        self.title = title
        self.parts = parts
        self.onSelect = onSelect
    }

    public var body: some View {
        NavigationStack {
            List {
                ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                    Button {
                        onSelect(part)
                    } label: {
                        HStack(spacing: 10) {
                            Text(part.sequence ?? "\(index + 1)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(minWidth: 22, alignment: .trailing)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(part.title)
                                    .lineLimit(2)
                                    .foregroundStyle(.primary)
                                Text("\(part.numTracks) tracks")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
