import SwiftUI
import Testing
@testable import WaniKani

struct ReviewStudyColumnTests {
    private struct Example {
        let window: ClosedRange<CGFloat>
        let usable: ClosedRange<CGFloat>
        let expectedWidth: CGFloat
        let expectedCenter: CGFloat
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func preservesStudyWidthBeforeBalancingAroundTheWindow(direction: LayoutDirection) {
        let cases = [
            Example(window: 0...951, usable: 0...867, expectedWidth: 600, expectedCenter: 475.5),
            Example(window: 0...951, usable: 84...951, expectedWidth: 600, expectedCenter: 475.5),
            Example(window: 0...466, usable: 0...382, expectedWidth: 350, expectedCenter: 191),
            Example(window: 0...678, usable: 84...678, expectedWidth: 562, expectedCenter: 381),
            Example(window: 0...734, usable: 0...650, expectedWidth: 600, expectedCenter: 334),
            Example(window: 0...402, usable: 0...402, expectedWidth: 370, expectedCenter: 201),
            Example(window: 0...874, usable: 60...814, expectedWidth: 600, expectedCenter: 437),
            Example(window: 475...925, usable: 490...860, expectedWidth: 338, expectedCenter: 675)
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

            #expect(midpoint == example.expectedCenter)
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
        #expect(column.width == 178)
        #expect(column.balancingInsets == EdgeInsets())

        let narrow = ReviewStudyColumn(safeFrame: CGRect(x: 300, y: 0, width: 120, height: 400),
                                      windowMidX: 210, layoutDirection: .leftToRight)
        #expect(narrow.width == 88)
        #expect(narrow.balancingInsets == EdgeInsets())
    }
}
