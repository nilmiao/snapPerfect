import CoreGraphics
import Testing
@testable import SnapCore

@Test func primaryScreenMapsToOrigin() {
    let r = CaptureGeometry.topLeftRect(cocoaFrame: CGRect(x: 0, y: 0, width: 1512, height: 982), primaryScreenHeight: 982)
    #expect(r == CGRect(x: 0, y: 0, width: 1512, height: 982))
}

@Test func externalScreenAboveAndRight() {
    // 外接屏在主屏右上方：AppKit 中 y=982 起（主屏之上），换算后 y 应为负
    let r = CaptureGeometry.topLeftRect(cocoaFrame: CGRect(x: 1512, y: 500, width: 2560, height: 1440), primaryScreenHeight: 982)
    #expect(r == CGRect(x: 1512, y: 982 - 1940, width: 2560, height: 1440))
    #expect(CaptureGeometry.rectArgument(r) == "1512,-958,2560,1440")
}

@Test func finderSlotIsGraveKey() {
    #expect(KeyNames.name(for: SlotKeys.finderKeyCode) == "`")
    #expect(SlotKeys.finder.bundleID == "com.apple.finder")
    #expect(!SlotKeys.keyCodes.contains(SlotKeys.finderKeyCode))
}
