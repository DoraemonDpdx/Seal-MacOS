import Foundation

public enum OutputLine: Equatable, Sendable {
    case progress(fraction: Double?, speed: String, eta: String)
    case file(String)
    case info(MediaInfo)
    case error(String)
    case other(String)

    public init(_ line: String) {
        if line.hasPrefix(Arguments.progressPrefix) {
            let fields = line.dropFirst(Arguments.progressPrefix.count)
                .split(separator: "|", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            if fields.count == 3 {
                let percent = Double(fields[0].replacingOccurrences(of: "%", with: ""))
                self = .progress(
                    fraction: percent.map { min(max($0 / 100, 0), 1) },
                    speed: fields[1].hasPrefix("Unknown") ? "" : fields[1],
                    eta: fields[2].hasPrefix("Unknown") || fields[2] == "NA" ? "" : fields[2])
                return
            }
        }
        if line.hasPrefix(Arguments.infoPrefix),
           let info = try? JSONDecoder().decode(
               MediaInfo.self, from: Data(line.dropFirst(Arguments.infoPrefix.count).utf8)) {
            self = .info(info)
        } else if line.hasPrefix(Arguments.filePrefix) {
            self = .file(String(line.dropFirst(Arguments.filePrefix.count)))
        } else if line.hasPrefix("ERROR:") {
            self = .error(line.dropFirst(6).trimmingCharacters(in: .whitespaces))
        } else {
            self = .other(line)
        }
    }
}

public enum Links {
    /// Every http(s) link in a blob of pasted text, without duplicates.
    public static func extract(from text: String) -> [String] {
        var seen = Set<String>()
        return text.split(whereSeparator: \.isWhitespace).compactMap { word in
            let s = String(word)
            guard let url = URL(string: s), let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https", url.host() != nil,
                  seen.insert(s).inserted else { return nil }
            return s
        }
    }
}
