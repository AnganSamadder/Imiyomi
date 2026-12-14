import Foundation
import Testing
@testable import WaniKani

struct ImiyomiSupportInfoTests {
    @Test func readsOnlyConfiguredDestinationsAndNumericAppDetails() {
        let info = ImiyomiSupportInfo(info: [
            "CFBundleShortVersionString": "1.0.1",
            "CFBundleVersion": "2",
            "ImiyomiPrivacyURL": "https://pages.swift.org/imiyomi/privacy/",
            "ImiyomiSupportURL": "https://pages.swift.org/support.html",
            "ImiyomiFeedbackEmail": "feedback+beta@swift.org"
        ])
        #expect(info.versionDescription == "Version 1.0.1 (Build 2)")
        #expect(info.privacyURL?.absoluteString == "https://pages.swift.org/imiyomi/privacy/")
        #expect(info.supportURL?.absoluteString == "https://pages.swift.org/support.html")
        #expect(info.quickReportURL?.absoluteString == "https://pages.swift.org/support.html#report")
        #expect(info.feedbackURL?.absoluteString == "mailto:feedback+beta@swift.org")
    }

    @Test func missingConfigurationDoesNotInventDestinationsOrVersion() {
        let info = ImiyomiSupportInfo(info: [:])
        #expect(info.privacyURL == nil)
        #expect(info.supportURL == nil)
        #expect(info.quickReportURL == nil)
        #expect(info.feedbackURL == nil)
        #expect(info.versionDescription == "Version unavailable")
    }

    @Test func invalidFieldsDoNotHideValidOnesOrExposeRawValues() {
        let info = ImiyomiSupportInfo(info: [
            "CFBundleShortVersionString": "$(MARKETING_VERSION)",
            "CFBundleVersion": "20",
            "ImiyomiPrivacyURL": 123,
            "ImiyomiSupportURL": "https://swift.org",
            "ImiyomiFeedbackEmail": "$(FEEDBACK_EMAIL)"
        ])
        #expect(info.versionDescription == "Build 20")
        #expect(info.privacyURL == nil)
        #expect(info.supportURL?.absoluteString == "https://swift.org")
        #expect(info.feedbackURL == nil)
        let badBuild = ImiyomiSupportInfo(info: [
            "CFBundleShortVersionString": "1.0", "CFBundleVersion": "2\nprivate"
        ])
        #expect(badBuild.versionDescription == "Version 1.0")
    }

    @Test(arguments: [
        "http://swift.org", "file:///privacy", "mailto:feedback@swift.org", "https://127.0.0.1",
        "https://localhost", "https://[::1]", "https://host.local", "https://help.example.com",
        "https://swift.org@other.org", "https://user:pass@swift.org/", "https://swift.org:443/",
        "https://swift.org/?id=1", "https://swift.org/#privacy", "https://swift.org/../redirect",
        "https://swift.org/%0a", "https://swift.org//host", "https://swift.org/$(POLICY_PATH)",
        "https://swift.org\\@other.org", "https://swift.org/\n", "https://bad..org"
    ])
    func rejectsUnsafeOrPlaceholderPages(_ value: String) {
        let info = ImiyomiSupportInfo(info: ["ImiyomiPrivacyURL": value, "ImiyomiSupportURL": value])
        #expect(info.privacyURL == nil)
        #expect(info.supportURL == nil)
        #expect(info.quickReportURL == nil)
    }

    @Test(arguments: [
        "mailto:a@swift.org", "a@swift.org?body=test", "a@swift.org\r\nBcc:b@swift.org",
        "a%0ab@swift.org", "a@swift.org,b@swift.org", "a b@swift.org", "a..b@swift.org",
        "@swift.org", "a@localhost", "a@example.org", "a@host.invalid", "a@-host.org",
        "a@swift.org#fragment", "a@swift.org/", "a@127.0.0.1"
    ])
    func onlyAcceptsOnePlainEmailAddress(_ value: String) {
        #expect(ImiyomiSupportInfo(info: ["ImiyomiFeedbackEmail": value]).feedbackURL == nil)
    }
}
