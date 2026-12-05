import Foundation
import Testing
@testable import SnapCore

private func tile(_ label: String?, url: String?, bundle: String? = nil, type: String = "file-tile") -> [String: Any] {
    var fileData: [String: Any] = [:]
    if let url { fileData["_CFURLString"] = url }
    var data: [String: Any] = ["file-data": fileData]
    if let label { data["file-label"] = label }
    if let bundle { data["bundle-identifier"] = bundle }
    return ["tile-type": type, "tile-data": data]
}

@Test func keepsDockOrderAndFields() {
    let apps = DockParser.parse(persistentApps: [
        tile("Orca", url: "file:///Applications/Orca.app/", bundle: "com.stablyai.orca"),
        tile("终端", url: "file:///System/Applications/Utilities/Terminal.app/", bundle: "com.apple.Terminal"),
    ])
    #expect(apps.map(\.name) == ["Orca", "终端"])
    #expect(apps[0].bundleID == "com.stablyai.orca")
    #expect(apps[1].url.path == "/System/Applications/Utilities/Terminal.app")
}

@Test func skipsSpacersBrokenAndNonApps() {
    let apps = DockParser.parse(persistentApps: [
        ["tile-type": "spacer-tile", "tile-data": [:] as [String: Any]],
        tile("A", url: "file:///Applications/A.app/"),
        tile("Doc", url: "file:///Users/x/Downloads/report.pdf"),
        tile("NoURL", url: nil),
        "garbage",
        tile("B", url: "file:///Applications/B.app/"),
    ])
    #expect(apps.map(\.name) == ["A", "B"])
}

@Test func acceptsPosixPathAndFallsBackToFileName() {
    let apps = DockParser.parse(persistentApps: [
        tile(nil, url: "/Applications/Some Tool.app"),
        tile("", url: "file:///Applications/Other%20App.app/"),
    ])
    #expect(apps.map(\.name) == ["Some Tool", "Other App"])
}

@Test func slotTableCoversTenKeys() {
    #expect(SlotKeys.keyCodes.count == 10)
    #expect(SlotKeys.labels == ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"])
    #expect(Set(SlotKeys.keyCodes).count == 10)
}
