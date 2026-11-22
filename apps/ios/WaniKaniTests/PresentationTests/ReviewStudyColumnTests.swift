import SwiftUI
import Testing
@testable import WaniKani

struct ReviewStudyColumnTests {
    private struct Example {
        let window: ClosedRange<CGFloat>
        let usable: ClosedRange<CGFloat>
        let expectedWidth: CGFloat
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func centersWithinTheWindowAndClearsEitherRail(direction: LayoutDirection) {
        let cases = [
            Example(window: 0...951, usable: 0...867, expectedWidth: 600),
            Example(window: 0...466, usable: 0...382, expectedWidth: 266),
            Example(window: 0...678, usable: 84...678, expectedWidth: 478),
            Example(window: 0...402, usable: 0...402, expectedWidth: 370),
            Example(window: 0...874, usable: 60...814, expectedWidth: 600),
            Example(window: 475...925, usable: 490...860, expectedWidth: 288)
        ]
        for example in cases {
            let safe = CGRect(x: example.usable.lowerBound, y: 20,
                              width: example.usable.upperBound - example.usable.lowerBound, height: 300)
            let windowMidX = (example.window.lowerBound + example.window.upperBound) / 2
            let column = ReviewStudyColumn(safeFrame: safe, windowMidX: windowMidX, layoutDirection: direction)
            let insets = column.balancingInsets
            let leftPadding = direction == .leftToRight ? insets.leading : insets.trailing
            let rightPadding = direction == .leftToRight ? insets.trailing : insets.leading
            let midpoint = (safe.minX + leftPadding + safe.maxX - rightPadding) / 2

            #expect(midpoint == windowMidX)
            #expect(column.width == example.expectedWidth)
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
