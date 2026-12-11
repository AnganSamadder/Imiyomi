import XCTest
@testable import WaniKaniCore

final class UsagePatternRepositoryTests: XCTestCase {
    func test_parsePatterns_extractsPatternNamesAndCommonCombinations() {
        let html = """
        <div class="subject-collocations__pattern-names">
          <a class="subject-collocations__pattern-name" aria-controls="collocations-1">学校で〜</a>
          <a class="subject-collocations__pattern-name" aria-controls="collocations-2">学校の〜</a>
        </div>
        <li class="subject-collocations__pattern-collocation" id="collocations-1">
          <div class="context-sentences">
            <p class="wk-text" lang="ja">学校で学ぶ</p>
            <p class="wk-text">to learn at school</p>
          </div>
          <div class="context-sentences">
            <p class="wk-text" lang="ja">学校でする</p>
            <p class="wk-text">to do at school</p>
          </div>
        </li>
        <li class="subject-collocations__pattern-collocation" id="collocations-2" hidden="hidden">
          <div class="context-sentences">
            <p class="wk-text" lang="ja">学校の先生</p>
            <p class="wk-text">schoolteacher &amp; instructor</p>
          </div>
        </li>
        """

        let patterns = OfficialUsagePatternRepository.parsePatterns(html: html)

        XCTAssertEqual(
            patterns,
            [
                UsagePattern(
                    name: "学校で〜",
                    combinations: [
                        UsageCombination(japanese: "学校で学ぶ", meaning: "to learn at school"),
                        UsageCombination(japanese: "学校でする", meaning: "to do at school")
                    ]
                ),
                UsagePattern(
                    name: "学校の〜",
                    combinations: [
                        UsageCombination(japanese: "学校の先生", meaning: "schoolteacher & instructor")
                    ]
                )
            ]
        )
    }
}
