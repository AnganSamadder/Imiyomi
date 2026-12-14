import SwiftUI
import WaniKaniCore

struct ImiyomiAboutView: View {
    private let info = ImiyomiSupportInfo.installed
    @Environment(\.isSampleAccount) private var isSampleAccount
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        AppScreen(title: "About Imiyomi", showsHeader: false) {
            AppCard {
                VStack(spacing: 6) {
                    Image("ImiyomiMark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 80, height: 80)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .accessibilityHidden(true)
                    Text("Imiyomi")
                        .font(.title.bold())
                    Text("Unofficial WaniKani client")
                    Text(info.versionDescription)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("about-app-info")
            }

            AppCard {
                NavigationLink {
                    ImiyomiPrivacyView()
                } label: {
                    AboutRow(title: "Privacy", icon: "hand.raised.fill")
                }
                .accessibilityIdentifier("about-privacy")
                if !isSampleAccount {
                    Divider()
                    NavigationLink {
                        ImiyomiFeedbackView()
                    } label: {
                        AboutRow(title: "Send Feedback", icon: "bubble.left.fill")
                    }
                    .accessibilityIdentifier("about-feedback")
                    if let url = info.supportURL {
                        Divider()
                        AboutExternalButton(title: "Imiyomi Support", url: url)
                    }
                    Text("Use the website for quick reports, TestFlight for details, or email if you need a reply.")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
                }
            }
            .buttonStyle(.plain)

            if !isSampleAccount {
                AppSectionTitle(icon: "message.fill", text: "WaniKani Support")
                AppCard {
                    Text("WaniKani and Tofugu don’t make or support Imiyomi.")
                    HelpOfficialHandoffButton(
                        destination: .support,
                        detailOverride: """
                            For WaniKani account, billing, or service issues, choose Chat with Us in the official \
                            Knowledge Guide.
                            """
                    )
                }
            }

            AppSectionTitle(icon: "books.vertical.fill", text: "Credits")
            AppCard {
                Text(HelpPublicFooterAttribution.copyright)
                ForEach(LinguisticEnrichmentManager.attributionEntries, id: \.self) { entry in
                    Divider()
                    Text(entry)
                }
                Divider()
                ForEach(Self.sources, id: \.address) { source in
                    if isSampleAccount {
                        Text(source.title)
                    } else if let url = URL(string: source.address) {
                        AboutExternalButton(title: source.title, url: url)
                    }
                }
            }
        }
        .navigationTitle("About Imiyomi")
        .navigationBarTitleDisplayMode(.inline)
    }

    private static let sources = [
        (title: "WaniKani API", address: "https://docs.api.wanikani.com/20170710/"),
        (title: "KanjiVG", address: "https://kanjivg.tagaini.net/"),
        (title: "Original stroke diagrams",
         address: "https://github.com/KanjiVG/kanjivg/tree/\(StrokeOrderProvider.sourceRevision)/kanji"),
        (title: "CC BY-SA 3.0", address: "https://creativecommons.org/licenses/by-sa/3.0/")
    ]
}

private struct ImiyomiFeedbackView: View {
    private let info = ImiyomiSupportInfo.installed
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        AppScreen(title: "Send Feedback", showsHeader: false) {
            if let url = info.quickReportURL {
                AppSectionTitle(icon: "safari.fill", text: "Quick report")
                AppCard {
                    Text("""
                        Choose a screen, problem, device and build. The website counts reports by day. It \
                        doesn’t ask for contact details, so you won’t get a reply there.
                        """)
                    Text(info.versionDescription)
                        .font(.headline)
                        .textSelection(.enabled)
                    AboutExternalButton(title: "Report on the Website", url: url)
                        .accessibilityIdentifier("feedback-quick-report")
                }
            }
            AppSectionTitle(icon: "paperplane.fill", text: "Through TestFlight")
            AppCard {
                Text("1. Open TestFlight and select Imiyomi in Apps.")
                Text("2. Tap Send Beta Feedback and choose Don’t Include Screenshot.")
                Text("""
                    3. Describe what you did, what you expected, and what happened. Review your message \
                    and tap Submit.
                    """)
                Divider()
                Text("Leave out your API token, account details, personal notes, screenshots, and logs.")
                    .font(.headline)
                Text("""
                    Apple receives TestFlight feedback and shares it with the developer. TestFlight may \
                    also include device and diagnostic information.
                    """)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.secondaryText(for: colorScheme))
            }
            if let url = info.feedbackURL {
                AppSectionTitle(icon: "envelope.fill", text: "By email")
                AppCard {
                    Text("Open a blank draft or copy this address into your email app.")
                    Text(url.path())
                        .textSelection(.enabled)
                    AboutExternalButton(title: "Email the Developer", url: url)
                        .accessibilityIdentifier("feedback-email")
                    Text("""
                        The developer will see your email address if you send a message. Include the app \
                        version to help identify the issue.
                        """)
                    Text(info.versionDescription)
                        .font(.headline)
                        .textSelection(.enabled)
                }
            }
        }
        .navigationTitle("Send Feedback")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ImiyomiPrivacyView: View {
    @Environment(\.isSampleAccount) private var isSampleAccount

    var body: some View {
        AppScreen(title: "Privacy", showsHeader: false) {
            if isSampleAccount {
                AppCard {
                    Text("Exiting discards the sample. The policy below describes connected accounts.")
                }
            }
            AppSectionTitle(icon: "key.fill", text: "Connecting to WaniKani")
            AppCard {
                Text("""
                    Imiyomi is an unofficial WaniKani client. It saves your personal access token in the \
                    iOS Keychain and sends it to the WaniKani API to access your account. Treat the token \
                    like a password.
                    """)
                Text("""
                    Imiyomi keeps a local copy of your profile, assignments, study content, review \
                    history, notes, and synonyms so you can see your progress.
                    """)
                if !isSampleAccount, let url = ImiyomiSupportInfo.installed.privacyURL {
                    Divider()
                    AboutExternalButton(title: "Imiyomi Privacy Policy", url: url)
                }
            }

            AppSectionTitle(icon: "graduationcap.fill", text: "Study and Saved Work")
            AppCard {
                Text("""
                    Lessons and reviews require an internet connection. Imiyomi sends lesson starts and \
                    review results to WaniKani, including assignment IDs, times, and mistake counts. These \
                    actions change your progress.
                    """)
                Text("""
                    When you save notes or synonyms, Imiyomi sends them to WaniKani. Avoid putting \
                    sensitive information in them.
                    """)
                Text("""
                    To resume study or check a submission, Imiyomi can keep your exact answers and \
                    unfinished sessions on this device. An answer in Saved Work doesn’t prove WaniKani \
                    received it.
                    """)
            }

            AppSectionTitle(icon: "network", text: "Community and downloads")
            AppCard {
                Text("""
                    Community opens the official WaniKani forum in your browser after you confirm. \
                    Imiyomi doesn’t send your API token with the link. The sample discussion is \
                    fictional and stays in the app.
                    """)
                Text("""
                    Audio and images load from addresses supplied by WaniKani. Imiyomi can request a \
                    KanjiVG stroke diagram from GitHub by character code and cache the diagram on this \
                    device.
                    """)
                Text("""
                    These services and sites you open can see your IP address and the requested resource, \
                    such as a particular kanji.
                    """)
            }

            AppSectionTitle(icon: "bell.fill", text: "Reminders and feedback")
            AppCard {
                Text("""
                    With permission, Imiyomi schedules study reminders on your device. Notifications can \
                    appear on the Lock Screen. You can change them in Settings → Notifications.
                    """)
                Text("""
                    Apple receives TestFlight feedback and can link it to your Apple Account. TestFlight \
                    can share feedback, contact details, usage, crash reports, and device information with \
                    the developer.
                    """)
                Text("""
                    The support website counts quick reports by day, screen, issue, device type and build. \
                    It doesn’t ask for a token, contact details or screenshots. The hosting service \
                    processes web requests to run the site.
                    """)
                Text("""
                    You can email the developer with privacy questions. Your address and message go to \
                    the developer’s Gmail inbox. Messages and attachments are kept only as long as needed to \
                    investigate and reply. You can ask the developer to remove them. Keep tokens and personal \
                    study data out of reports.
                    """)
            }

            AppSectionTitle(icon: "lock.shield.fill", text: "Removing access")
            AppCard {
                Text("""
                    Check Saved Work and resolve uncertain submissions before signing out, replacing your \
                    token, or removing the app. You could lose local answers.
                    """)
                Text("""
                    Signing out in Settings → Data and Account removes the saved token and local account \
                    data. Preferences and downloaded reference files can remain.
                    """)
                Text("""
                    Signing out doesn’t delete your WaniKani account, reverse changes, or revoke a token. \
                    To stop a token from working, revoke it on WaniKani under Settings → API Tokens.
                    """)
                if !isSampleAccount {
                    SecureExternalHandoffButton(destination: .apiTokens)
                }
            }
        }
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct AboutRow: View {
    let title: String
    let icon: String
    var external = false

    var body: some View {
        HStack(spacing: 12) {
            Label(title, systemImage: icon)
                .font(.body.weight(.semibold))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: external ? "arrow.up.right.square" : "chevron.right")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private struct AboutExternalButton: View {
    let title: String
    let url: URL
    @Environment(\.openURL) private var openURL
    @State private var confirming = false
    @State private var failed = false
    private var isEmail: Bool { url.scheme == "mailto" }

    var body: some View {
        Button {
            confirming = true
        } label: {
            AboutRow(title: title, icon: isEmail ? "envelope" : "safari", external: true)
        }
        .buttonStyle(.plain)
        .alert(title, isPresented: $confirming) {
            Button(isEmail ? "Open Email Draft" : "Continue in Browser") {
                guard HelpSystemActionPolicy.currentProcess == .allowed else {
                    failed = true
                    return
                }
                openURL(url) { accepted in
                    failed = !accepted
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(isEmail ? "Open a blank message to \(url.path())?" : url.absoluteString)
        }
        .alert("Couldn’t Open \(title)", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            if HelpSystemActionPolicy.currentProcess == .fixtureBlocked {
                Text("External actions are disabled during testing.")
            } else if isEmail {
                Text("Copy the address into your email app or send feedback through TestFlight.")
            } else {
                Text("Try again or open this address in your browser. \(url.absoluteString)")
            }
        }
    }
}
