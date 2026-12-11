import SwiftUI

struct StudySynonymsView: View {
    let synonyms: [String]
    let identifiers: Identifiers
    let isLocked: Bool
    let save: (@MainActor (StudySynonymEdit) async -> Bool)?

    struct Identifiers {
        let summary: String
        let open: String
        let input: String
        let add: String

        static let subject = Self(summary: "subject-detail-user-synonyms",
                                  open: "subject-detail-open-synonym",
                                  input: "subject-detail-synonym-field",
                                  add: "subject-detail-add-synonym-button")
        static let review = Self(summary: "review-user-synonyms",
                                 open: "review-edit-synonyms",
                                 input: subject.input, add: subject.add)
        static let lesson = Self(summary: "lesson-user-synonyms", open: "lesson-open-synonym",
                                 input: "lesson-synonym-field", add: "lesson-add-synonym-button")
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isAdding = false
    @State private var isManaging = false
    @State private var isSubmitting = false
    @State private var input = ""
    @State private var submittedEdit: StudySynonymEdit?
    @FocusState private var isInputFocused: Bool

    init(
        synonyms: [String], identifiers: Identifiers, isLocked: Bool = false,
        save: (@MainActor (StudySynonymEdit) async -> Bool)? = nil
    ) {
        self.synonyms = synonyms
        self.identifiers = identifiers
        self.isLocked = isLocked
        self.save = save
    }

    private var trimmedInput: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var isDuplicate: Bool {
        !trimmedInput.isEmpty && synonyms.contains { StudySynonymEdit.matches($0, trimmedInput) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your Synonyms")
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            if synonyms.isEmpty {
                if save == nil {
                    Text("No synonyms")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier(identifiers.summary)
                }
            } else if isManaging {
                ForEach(synonyms, id: \.self) { synonym in
                    HStack {
                        Text(japanese: synonym)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button(role: .destructive) {
                            submit(.remove(synonym))
                        } label: {
                            Image(systemName: "minus.circle")
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.red)
                        .disabled(isLocked || isSubmitting)
                        .accessibilityLabel("Remove \(synonym)")
                    }
                }
            } else {
                SynonymChipLayout {
                    ForEach(synonyms, id: \.self) { synonym in
                        Text(japanese: synonym)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(.fill.secondary, in: Capsule())
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(japanese: synonyms.joined(separator: ", ")))
                .accessibilityIdentifier(identifiers.summary)
            }

            if save != nil {
                if isAdding {
                    addField
                } else {
                    controls
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: synonyms) { _, saved in
            if saved.isEmpty { isManaging = false }
            if let submittedEdit, submittedEdit.applying(to: saved) == saved {
                finish(submittedEdit)
            }
        }
    }

    private var controlLayout: AnyLayout {
        if dynamicTypeSize.isAccessibilitySize {
            AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
        } else {
            AnyLayout(HStackLayout(spacing: 14))
        }
    }

    private var controls: some View {
        controlLayout {
            if !isManaging {
                Button {
                    isAdding = true
                } label: {
                    Label("Add Synonym", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tint)
                .disabled(isLocked || isSubmitting)
                .accessibilityIdentifier(identifiers.open)
            }

            if !synonyms.isEmpty {
                Button {
                    isManaging.toggle()
                } label: {
                    Text(isManaging ? "Finish Editing" : "Edit Synonyms")
                        .font(.subheadline)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isLocked || isSubmitting)
            }
        }
    }

    private var addField: some View {
        VStack(alignment: .leading, spacing: 4) {
            controlLayout {
                TextField("Enter a synonym", text: $input)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)
                    .focused($isInputFocused)
                    .onAppear { isInputFocused = !isLocked }
                    .onSubmit(add)
                    .disabled(isLocked || isSubmitting)
                    .accessibilityIdentifier(identifiers.input)
                Button(isSubmitting ? "Adding…" : "Add", action: add)
                    .appProminentButtonStyle()
                    .disabled(trimmedInput.isEmpty || isDuplicate || isLocked || isSubmitting)
                    .accessibilityIdentifier(identifiers.add)
            }
            if isDuplicate {
                Text("You’ve already added this synonym.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button {
                isInputFocused = false
                isAdding = false
                input = ""
                submittedEdit = nil
            } label: {
                Text("Cancel")
                    .font(.subheadline)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isLocked || isSubmitting)
        }
    }

    private func add() {
        guard !trimmedInput.isEmpty, !isDuplicate else { return }
        submit(.add(trimmedInput))
    }

    private func submit(_ edit: StudySynonymEdit) {
        guard let save, !isLocked, !isSubmitting else { return }
        submittedEdit = edit
        isSubmitting = true
        Task {
            let confirmed = await save(edit)
            isSubmitting = false
            if confirmed { finish(edit) }
        }
    }

    private func finish(_ edit: StudySynonymEdit) {
        guard submittedEdit == edit else { return }
        submittedEdit = nil
        if case .add(let value) = edit, StudySynonymEdit.matches(input, value) {
            isInputFocused = false
            isAdding = false
            input = ""
        }
    }
}

private struct SynonymChipLayout: Layout {
    private let spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(for: subviews, width: proposal.width ?? .infinity)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(for: subviews, width: bounds.width)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                anchor: .topLeading, proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func frames(for subviews: Subviews, width: CGFloat) -> [CGRect] {
        var origin = CGPoint.zero
        var rowHeight: CGFloat = 0
        return subviews.map { view in
            let size = view.sizeThatFits(ProposedViewSize(width: width.isFinite ? width : nil, height: nil))
            if origin.x > 0, origin.x + size.width > width {
                origin.x = 0
                origin.y += rowHeight + spacing
                rowHeight = 0
            }
            let frame = CGRect(origin: origin, size: size)
            origin.x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            return frame
        }
    }
}
