import SwiftUI
import WaniKaniCore

struct ReviewKanaChartView: View {
    struct KanaEntry: Identifiable {
        let romaji: String
        let kana: String
        var id: String { kana }

        init(romaji: String) {
            self.romaji = romaji
            kana = RomajiKanaConverter.convert(romaji, targetScript: .hiragana)
        }
    }

    struct KanaGroup: Identifiable {
        let title: String
        let entries: [KanaEntry]
        var id: String { title }

        init(title: String, spellings: String) {
            self.title = title
            entries = spellings.split(separator: " ").map { KanaEntry(romaji: String($0)) }
        }
    }

    let answer: String
    let onInsert: (String) -> Void
    let onBackspace: () -> Void
    @AppAppearance private var appearance
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @ScaledMetric(relativeTo: .body) private var minimumCellWidth = 80

    // Use spellings accepted by the existing keyboard converter, so the hint
    // and the selectable value cannot diverge into separate kana tables.
    static let groups = [
        KanaGroup(title: "Basic", spellings: "a i u e o ka ki ku ke ko sa shi su se so ta chi tsu te to na ni nu ne no ha hi fu he ho ma mi mu me mo ya yu yo ra ri ru re ro wa wo nn"),
        KanaGroup(title: "Voiced", spellings: "ga gi gu ge go za ji zu ze zo da di du de do ba bi bu be bo pa pi pu pe po"),
        KanaGroup(title: "Combined", spellings: "kya kyu kyo sha shu sho cha chu cho nya nyu nyo hya hyu hyo mya myu myo rya ryu ryo gya gyu gyo ja ju jo dya dyu dyo bya byu byo pya pyu pyo"),
        KanaGroup(title: "Small", spellings: "xa xi xu xe xo xya xyu xyo xtsu")
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    currentAnswer
                    if verticalSizeClass == .compact {
                        backspace.labelStyle(.iconOnly).fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, verticalSizeClass == .compact ? 6 : 12)
                .fixedSize(horizontal: false, vertical: true)

                ScrollView {
                    kanaGroups.padding()
                }
                .clipped()
                .accessibilityIdentifier("review-kana-grid")

                if verticalSizeClass != .compact {
                    backspace
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                }
            }
            .background(appearance.screenBackground.ignoresSafeArea())
            .navigationTitle("Kana Chart")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(appearance.screenBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(colorScheme, for: .navigationBar)
            .toolbar {
                LegibleToolbarAction(
                    title: "Done",
                    placement: .topBarTrailing,
                    background: appearance.screenBackground,
                    id: "review-kana-done-button",
                    hint: "Returns to your answer without submitting it."
                ) { dismiss() }
            }
        }
    }

    private var currentAnswer: some View {
        let layout = verticalSizeClass == .compact
            ? AnyLayout(HStackLayout(spacing: 12))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
        return layout {
            Text("Current answer")
                .font(.caption.weight(.semibold))
                .fixedSize(horizontal: verticalSizeClass == .compact, vertical: true)
            ViewThatFits(in: .horizontal) {
                answerText
                ScrollView(.horizontal) {
                    answerText
                }
                .defaultScrollAnchor(answer.isEmpty ? .leading : .trailing)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(appearance.screenBackground.legibleForeground)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var answerText: some View {
        Text(japanese: answer.isEmpty ? "Tap kana below" : answer)
            .font(.title2.weight(.semibold))
            .fixedSize()
            .accessibilityIdentifier("review-kana-current-answer")
    }

    private var kanaGroups: some View {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(Self.groups) { group in
                VStack(alignment: .leading, spacing: 12) {
                    Text(group.title)
                        .font(.headline)
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: minimumCellWidth), spacing: 10)],
                        spacing: 6
                    ) {
                        ForEach(group.entries) { entry in
                            Button {
                                onInsert(entry.kana)
                            } label: {
                                VStack(spacing: 4) {
                                    Text(entry.kana)
                                        .font(.title2.weight(.medium))
                                    Text(entry.romaji)
                                        .font(.caption)
                                }
                                .foregroundStyle(Color.primary)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, minHeight: 48)
                            }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("review-kana-\(entry.kana)")
                            .accessibilityLabel("Insert \(entry.kana)")
                            .accessibilityHint("Type \(entry.romaji) on the keyboard.")
                        }
                    }
                }
            }
        }
    }

    private var backspace: some View {
        Button(action: onBackspace) {
            Label("Backspace", systemImage: "delete.left")
                .foregroundStyle(appearance.cardBackground.legibleForeground)
                .frame(minWidth: 56, maxWidth: .infinity, minHeight: 44)
                .padding(.vertical, 6)
                .background(appearance.cardBackground, in: Capsule())
                .overlay(Capsule().strokeBorder(appearance.secondaryControlBorder))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(answer.isEmpty)
        .accessibilityIdentifier("review-kana-backspace-button")
        .accessibilityHint("Deletes the last character without submitting your answer.")
    }
}
