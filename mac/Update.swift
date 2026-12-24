import AppKit

/// Release builds carry the short commit SHA they were made from (NimayCommit in Info.plist) and
/// releases are tagged with it, so a different tag on the latest release means an update.
final class Updater {
    private let commit = Bundle.main.infoDictionary?["NimayCommit"] as? String ?? "dev"
    private let asset = "nimay-macos.zip"
    private var busy = false

    private struct Release: Decodable {
        struct Asset: Decodable { let name: String; let browser_download_url: URL }
        let tag_name: String
        let assets: [Asset]
    }
    private struct Failure: LocalizedError { let errorDescription: String? }

    /// Unless `asked`, says nothing except that there is an update.
    @MainActor func check(asked: Bool) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        guard commit != "dev" else {
            if asked { tell("Updates are off", "This is a development build.") }
            return
        }
        var updating = false
        do {
            var q = URLRequest(url: URL(string: "https://api.github.com/repos/mepkn/nimay/releases/latest")!,
                               cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
            q.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            let (data, r) = try await URLSession.shared.data(for: q)
            try ok(r)
            let latest = try JSONDecoder().decode(Release.self, from: data)
            if latest.tag_name == commit {
                if asked { tell("You're up to date", "Nimay \(commit) is the latest version.") }
                return
            }
            guard let url = latest.assets.first(where: { $0.name == asset })?.browser_download_url else {
                throw Failure(errorDescription: "Release \(latest.tag_name) has no \(asset)")
            }
            guard tell("Update available", "Nimay \(latest.tag_name) is available (you have \(commit)). Update and restart now?",
                       ["Update & Restart", "Later"]) == .alertFirstButtonReturn else { return }
            updating = true
            try await install(url)
        } catch {
            if asked || updating { tell("Update failed", error.localizedDescription) }
        }
    }

    private func ok(_ r: URLResponse) throws {
        let code = (r as? HTTPURLResponse)?.statusCode ?? 0
        if code != 200 { throw Failure(errorDescription: "GitHub answered \(code)") }
    }

    /// Unpacks the new app, then a script waits for this one to quit, swaps them and opens the new one.
    @MainActor private func install(_ url: URL) async throws {
        let fm = FileManager.default
        let app = Bundle.main.bundleURL
        guard fm.isWritableFile(atPath: app.deletingLastPathComponent().path) else {
            throw Failure(errorDescription: "Can't replace \(app.path): the folder isn't writable")
        }
        let (zip, r) = try await URLSession.shared.download(from: url)
        defer { try? fm.removeItem(at: zip) }
        try ok(r)
        let tmp = fm.temporaryDirectory.appendingPathComponent("nimay-update-\(UUID().uuidString)")
        do {
            try run("/usr/bin/ditto", "-x", "-k", zip.path, tmp.path)
            let new = tmp.appendingPathComponent("Nimay.app")
            guard Bundle(url: new)?.bundleIdentifier == Bundle.main.bundleIdentifier else {
                throw Failure(errorDescription: "The download isn't Nimay")
            }
            try run("/usr/bin/codesign", "--verify", new.path) // catches a damaged download
            try run("/usr/bin/xattr", "-cr", new.path)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = ["-c", Self.swap, "sh", "\(getpid())", app.path, new.path, tmp.path]
            try p.run()
        } catch {
            try? fm.removeItem(at: tmp)
            throw error
        }
        NSApp.terminate(nil)
    }

    /// If the new app can't be moved in, the old one is put back.
    private static let swap = """
        pid=$1 old=$2 new=$3 tmp=$4
        while kill -0 "$pid" 2>/dev/null; do sleep 0.2; done
        rm -rf "$old.old"
        if mv "$old" "$old.old"; then
          if mv "$new" "$old"; then rm -rf "$old.old"; else rm -rf "$old"; mv "$old.old" "$old"; fi
        fi
        rm -rf "$tmp"
        open "$old"
        """

    private func run(_ tool: String, _ args: String...) throws {
        let p = try Process.run(URL(fileURLWithPath: tool), arguments: args)
        p.waitUntilExit()
        if p.terminationStatus != 0 { throw Failure(errorDescription: "\(tool) failed (\(p.terminationStatus))") }
    }

    @MainActor @discardableResult
    private func tell(_ title: String, _ text: String, _ buttons: [String] = ["OK"]) -> NSApplication.ModalResponse {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        buttons.forEach { a.addButton(withTitle: $0) }
        NSApp.activate(ignoringOtherApps: true)
        return a.runModal()
    }
}
