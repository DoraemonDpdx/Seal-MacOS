// Resolves a Finder alias record the way Finder reads a DMG window's background, and prints the path.
// Usage: swift resolve_alias.swift <alias record file>
import CoreFoundation
import Foundation

let record = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
guard let bookmark = CFURLCreateBookmarkDataFromAliasRecord(kCFAllocatorDefault, record as CFData)?.takeRetainedValue() else {
    FileHandle.standardError.write(Data("The alias record could not be read\n".utf8))
    exit(2)
}
var stale = false
let url = try URL(resolvingBookmarkData: bookmark as Data, options: [.withoutUI, .withoutMounting], bookmarkDataIsStale: &stale)
print(url.path)
