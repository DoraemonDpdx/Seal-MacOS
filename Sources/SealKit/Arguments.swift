import Foundation

public enum Arguments {
    public static let progressPrefix = "SEALPROGRESS|"
    public static let filePrefix = "SEALFILE|"
    public static let infoPrefix = "SEALINFO|"

    /// Options shared by the metadata lookup and the download.
    static func network(_ o: DownloadOptions) -> [String] {
        var a: [String] = []
        if !o.cookieFile.isEmpty { a += ["--cookies", o.cookieFile] }
        else if o.cookieBrowser != .none { a += ["--cookies-from-browser", o.cookieBrowser.rawValue] }
        if !o.userAgent.isEmpty { a += ["--user-agent", o.userAgent] }
        if !o.proxy.isEmpty { a += ["--proxy", o.proxy] }
        if o.forceIPv4 { a.append("-4") }
        return a
    }

    public static func info(url: String, options o: DownloadOptions, playlist: Bool = true) -> [String] {
        ["--ignore-config", "--flat-playlist", "--dump-single-json", "--no-warnings",
         "--socket-timeout", "15", "-R", "2",
         playlist ? "--yes-playlist" : "--no-playlist"] + network(o) + ["--", url]
    }

    public static func formatSorter(_ o: DownloadOptions) -> String {
        if !o.sortingFields.isEmpty { return o.sortingFields }
        if o.audioOnly { return "" }
        let resolution = switch o.resolution {
        case .best: ""
        case .smallest: "+res"
        default: "res:\(o.resolution.rawValue)"
        }
        let parts: [String] = switch o.videoPreset {
        case .compatibility: ["proto", "vcodec:h264", "ext", resolution]
        case .quality: [resolution, "vcodec:av01"]
        case .unspecified: [resolution]
        }
        return parts.filter { !$0.isEmpty }.joined(separator: ",")
    }

    /// - Parameters:
    ///   - playlistIndex: 1-based index when `url` is a playlist and one entry is wanted.
    public static func download(
        url: String, options o: DownloadOptions, playlistIndex: Int? = nil, archive: String = ""
    ) -> [String] {
        var a = ["--ignore-config", "--no-mtime", "--newline", "--progress", "--no-simulate",
                 "--progress-template",
                 "download:\(progressPrefix)%(progress._percent_str)s|%(progress._speed_str)s|%(progress._eta_str)s",
                 "--print", "before_dl:\(infoPrefix)%(.{title,uploader,channel,thumbnail,extractor_key})j",
                 "--print", "after_move:\(filePrefix)%(filepath)s"]
        if o.incognito { a.append("--no-cache-dir") }
        a += network(o)
        if o.verbose { a.append("-v") }
        if o.restrictFilenames { a.append("--restrict-filenames") }
        if o.useDownloadArchive, !archive.isEmpty { a += ["--download-archive", archive] }
        if o.rateLimitKB > 0 { a += ["-r", "\(o.rateLimitKB)K"] }

        if let playlistIndex { a += ["--yes-playlist", "--playlist-items", String(playlistIndex)] }
        else { a.append(o.downloadPlaylist ? "--yes-playlist" : "--no-playlist") }

        if o.useAria2c { a += ["--downloader", "aria2c"] }
        else if o.concurrentFragments > 1 { a += ["--concurrent-fragments", String(o.concurrentFragments)] }

        if o.downloadSubtitles {
            if o.autoSubtitles { a.append("--write-auto-subs") }
            if !o.subtitleLanguages.isEmpty { a += ["--sub-langs", o.subtitleLanguages] }
            if o.embedSubtitles && !o.audioOnly { a.append("--embed-subs") } else { a.append("--write-subs") }
            if o.subtitleFormat != .original { a += ["--convert-subs", o.subtitleFormat.rawValue] }
        }

        let sorter = formatSorter(o)
        if !o.formatID.isEmpty { a += ["-f", o.formatID] }
        else if !sorter.isEmpty { a += ["-S", sorter] }

        if o.audioOnly {
            a.append("-x")
            if o.audioFormat != .original { a += ["--audio-format", o.audioFormat.rawValue, "--audio-quality", "0"] }
            if o.embedMetadata {
                a += ["--embed-metadata", "--embed-thumbnail", "--convert-thumbnails", "jpg"]
                if o.cropArtwork {
                    a += ["--ppa", #"ThumbnailsConvertor+ffmpeg_o:-c:v mjpeg -vf crop="'if(gt(ih,iw),iw,ih)':'if(gt(iw,ih),ih,iw)'""#]
                }
            }
            a += ["--parse-metadata", "%(release_year,upload_date)s:%(meta_date)s"]
            a += ["--parse-metadata", "%(album,playlist,title)s:%(meta_album)s"]
            if playlistIndex != nil {
                a += ["--parse-metadata", "%(track_number,playlist_index)d:%(meta_track)s"]
            }
        } else {
            if o.embedMetadata { a.append("--embed-metadata") }
            if o.embedThumbnail { a.append("--embed-thumbnail") }
            if o.mergeToMKV { a += ["--remux-video", "mkv", "--merge-output-format", "mkv"] }
            else if o.videoPreset == .compatibility { a += ["--merge-output-format", "mp4/mkv"] }
        }

        if o.saveThumbnail { a += ["--write-thumbnail", "--convert-thumbnails", "png"] }
        if o.sponsorBlock { a += ["--sponsorblock-remove", o.sponsorBlockCategories] }

        let clipped = !o.clipStart.isEmpty || !o.clipEnd.isEmpty
        if clipped {
            let start = o.clipStart.isEmpty ? "0" : o.clipStart
            let end = o.clipEnd.isEmpty ? "inf" : o.clipEnd
            a += ["--download-sections", "*\(start)-\(end)"]
        } else if !o.audioOnly && o.embedMetadata {
            a.append("--embed-chapters")
        }

        // -P is not template-expanded, so subfolders go into the -o template.
        var template = o.outputTemplate.isEmpty ? "%(title).200B.%(ext)s" : o.outputTemplate
        if !o.title.isEmpty {
            template = sanitizedFileName(o.title) + ".%(ext)s"
        }
        if clipped { template = template.replacingOccurrences(of: ".%(ext)s", with: " [%(section_start)d-%(section_end)d].%(ext)s") }
        if playlistIndex != nil && o.subfolderPerPlaylist { template = "%(playlist)s/" + template }
        if o.subfolderPerSite { template = "%(extractor_key)s/" + template }
        let directory = !o.customDirectory.isEmpty ? o.customDirectory
            : o.audioOnly ? o.audioDirectory : o.videoDirectory
        if !directory.isEmpty { a += ["-P", directory] }

        if o.splitChapters {
            a += ["--split-chapters", "-o", "chapter:%(title).200B/%(section_number)d - %(section_title).200B.%(ext)s"]
        }
        a += ["-o", template, "--", url]
        return a
    }

    public static func custom(configPath: String, options o: DownloadOptions, urls: [String]) -> [String] {
        var a = ["--ignore-config", "--newline", "--config-locations", configPath]
        if !o.videoDirectory.isEmpty { a += ["-P", o.videoDirectory] }
        a += network(o)
        return a + ["--"] + urls
    }

    static func sanitizedFileName(_ name: String) -> String {
        name.replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: "%", with: "%%")
    }
}
