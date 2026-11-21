import SwiftUI
import Testing
@testable import WaniKani

struct ReviewStudyColumnTests {
    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func centersWithinTheWindowAndClearsEitherRail(direction: LayoutDirection) {
        // Window origin, width, physical left/right obstructions, expected card width.
        let cases: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0, 951, 0, 84, 600),
            (0, 466, 0, 84, 266),
            (0, 678, 84, 0, 478),
            (0, 402, 0, 0, 370),
            (0, 874, 60, 60, 600),
            (475, 450, 15, 65, 288)
        ]
        for (origin, width, left, right, expectedWidth) in cases {
            let safe = CGRect(x: origin + left, y: 20, width: width - left - right, height: 300)
            let windowMidX = origin + width / 2
            let column = ReviewStudyColumn(safeFrame: safe, windowMidX: windowMidX, layoutDirection: direction)
            let insets = column.balancingInsets
            let leftPadding = direction == .leftToRight ? insets.leading : insets.trailing
            let rightPadding = direction == .leftToRight ? insets.trailing : insets.leading
            let midpoint = (safe.minX + leftPadding + safe.maxX - rightPadding) / 2

            #expect(midpoint == windowMidX)
            #expect(column.width == expectedWidth)
            #expect(midpoint - column.width / 2 >= safe.minX + AppTheme.screenPadding)
            #expect(midpoint + column.width / 2 <= safe.maxX - AppTheme.screenPadding)
            #expect(insets.top == 0 && insets.bottom == 0)
        }
    }

    @Test
    func keepsAnEditableColumnWhenTheWindowCenterIsObstructed() {
        let safe = CGRect(x: 300, y: 0, width: 210, height: 400)
        let column = ReviewStudyColumn(safeFrame: safe, windowMidX: 255, layoutDirection: .leftToRight)
        #expect(column.width == 160)
        #expect(column.balancingInsets.leading == 0)
        #expect(column.balancingInsets.trailing == 18)

        let narrow = ReviewStudyColumn(safeFrame: CGRect(x: 300, y: 0, width: 120, height: 400),
                                      windowMidX: 210, layoutDirection: .leftToRight)
        #expect(narrow.width == 88)
        #expect(narrow.balancingInsets == EdgeInsets())
    }
}
