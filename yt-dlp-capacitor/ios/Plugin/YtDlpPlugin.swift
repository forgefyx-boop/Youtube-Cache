import Capacitor
import Foundation

private struct YTTask {
    let id: String
    let videoId: String
    let title: String
    let url: String
    let mode: String
    let dir: URL
    let progressPath: URL
    let cancelPath: URL
    let startedAt: Date
}

@objc(YtDlpPlugin)
public class YtDlpPlugin: CAPPlugin {
    private let queue = DispatchQueue(label: "videofinder.ytdlp.serial", qos: .utility)
    private var tasks: [String: YTTask] = [:]
    private var startedPython = false
    private var lastEventByTask: [String: [String: Any]] = [:]
    private let eventLock = NSLock()

    private var documents: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first! }
    private var cacheDir: URL { documents.appendingPathComponent("Cache", isDirectory: true) }
    private var downloadsDir: URL { documents.appendingPathComponent("Downloads", isDirectory: true) }
    private var libraryDir: URL { documents.appendingPathComponent("Library", isDirectory: true) }

    public override func load() {
        [cacheDir, downloadsDir, libraryDir].forEach { try? FileManager.default.createDirectory(at: $0, withIntermediateDirectories: true) }
    }

    @objc func prepare(_ call: CAPPluginCall) {
        queue.async {
            do {
                if !YTPythonRunner.isStarted() {
                    guard let paths = self.pythonRuntimePaths() else {
                        call.resolve(["ready": false, "error": "Python resources are missing from the app bundle. Rebuild the iOS app."])
                        return
                    }
                    var err: NSError?
                    let ok = YTPythonRunner.start(withPythonHome: paths.pythonHome.path, resourcePath: paths.app.path, error: &err)
                    if !ok {
                        call.resolve(["ready": false, "error": err?.localizedDescription ?? "failed to start python"])
                        return
                    }
                }
                call.resolve(["ready": true])
            }
        }
    }

    @objc func start(_ call: CAPPluginCall) {
        guard let id = call.getString("id"), let title = call.getString("title"), let url = call.getString("url"), let mode = call.getString("mode") else {
            call.reject("missing id/title/url/mode"); return
        }
        let format = call.getString("format") ?? "best[ext=mp4]"
        let taskId = UUID().uuidString
        let dir = mode == "download" ? downloadsDir : cacheDir
        let task = YTTask(id: taskId, videoId: id, title: title, url: url, mode: mode, dir: dir,
                          progressPath: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("ytdlp-\(taskId).jsonl"),
                          cancelPath: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("ytdlp-\(taskId).cancel"),
                          startedAt: Date())
        try? FileManager.default.removeItem(at: task.cancelPath)
        tasks[taskId] = task
        call.resolve(["taskId": taskId])
        queue.async { self.run(task, format: format) }
    }

    @objc func cancel(_ call: CAPPluginCall) {
        guard let taskId = call.getString("taskId") else { call.reject("missing taskId"); return }
        if let task = tasks[taskId] {
            try? Data().write(to: task.cancelPath)
            call.resolve(["cancelled": true])
        } else {
            call.resolve(["cancelled": false])
        }
    }

    @objc func library(_ call: CAPPluginCall) {
        queue.async {
            var items: [[String: Any]] = []
            let fm = FileManager.default
            if let files = try? fm.contentsOfDirectory(at: self.libraryDir, includingPropertiesForKeys: [.creationDateKey, .fileSizeKey]) {
                for file in files where file.pathExtension == "json" {
                    if let data = try? Data(contentsOf: file), let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                        items.append(obj)
                    }
                }
            }
            call.resolve(["items": items])
        }
    }

    @objc func remove(_ call: CAPPluginCall) {
        guard let id = call.getString("id") else { call.reject("missing id"); return }
        let mode = call.getString("mode")
        queue.async {
            var removed = false
            let meta = self.libraryDir.appendingPathComponent("\(id).json")
            var modeFromDisk: String?
            if let data = try? Data(contentsOf: meta), let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                modeFromDisk = obj["mode"] as? String
            }
            let targetMode = mode ?? modeFromDisk
            let dirs = targetMode == nil ? [self.cacheDir, self.downloadsDir] : [targetMode == "download" ? self.downloadsDir : self.cacheDir]
            for dir in dirs {
                if let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
                    for file in files where file.lastPathComponent.contains("[\(id)]") || file.deletingPathExtension().lastPathComponent.hasSuffix("[\(id)]") {
                        try? FileManager.default.removeItem(at: file); removed = true
                    }
                }
            }
            if FileManager.default.fileExists(atPath: meta.path) { try? FileManager.default.removeItem(at: meta); removed = true }
            call.resolve(["removed": removed])
        }
    }

    private func run(_ task: YTTask, format: String) {
        emit(["taskId": task.id, "videoId": task.videoId, "mode": task.mode, "state": "queued", "percent": 0])
        if !startedPython {
            preparePythonBlocking()
        }
        guard startedPython else {
            emit(["taskId": task.id, "videoId": task.videoId, "mode": task.mode, "state": "error", "error": "Python runtime not available"])
            tasks[task.id] = nil
            return
        }

        let outTemplate = task.dir.appendingPathComponent("%(title)s [%(id)s].%(ext)s").path
        let before = Set((try? FileManager.default.contentsOfDirectory(atPath: task.dir.path)) ?? [])
        let stopPolling = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .utility).async {
            while stopPolling.wait(timeout: .now() + 0.4) == .timedOut {
                self.emitLatestProgress(for: task)
            }
        }
        let rc = YTPythonRunner.runYtDlp(with: task.url, outTemplate: outTemplate, progressPath: task.progressPath.path, cancelPath: task.cancelPath.path, format: format)
        stopPolling.signal()
        emitLatestProgress(for: task)
        let after = (try? FileManager.default.contentsOfDirectory(atPath: task.dir.path)) ?? []
        let newFiles = after.filter { !before.contains($0) }.map { task.dir.appendingPathComponent($0) }
        let cancelled = FileManager.default.fileExists(atPath: task.cancelPath.path)
        cleanupTemp(task)

        if cancelled {
            emit(["taskId": task.id, "videoId": task.videoId, "mode": task.mode, "state": "cancelled", "percent": 0])
        } else {
            var file = newestUsableFile(newFiles, startedAt: task.startedAt)
            var finalRC = rc
            let fallback = "best[ext=mp4]"
            if file == nil && !format.contains("[ext=mp4]") {
                emit(["taskId": task.id, "videoId": task.videoId, "mode": task.mode, "state": "running", "percent": 0, "label": "Retrying iOS-playable stream"])
                finalRC = YTPythonRunner.runYtDlp(with: task.url, outTemplate: outTemplate, progressPath: task.progressPath.path, cancelPath: task.cancelPath.path, format: fallback)
                let retryFiles = (try? FileManager.default.contentsOfDirectory(atPath: task.dir.path)) ?? []
                let retryNew = retryFiles.filter { !before.contains($0) }.map { task.dir.appendingPathComponent($0) }
                file = newestUsableFile(retryNew, startedAt: task.startedAt)
            }
            if let file = file {
                let size = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? Int ?? 0
                let item: [String: Any] = [
                    "id": task.videoId,
                    "title": task.title,
                    "mode": task.mode,
                    "path": file.path,
                    "name": file.lastPathComponent,
                    "size": size,
                    "created": ISO8601DateFormatter().string(from: Date()),
                    "broken": size < 64 * 1024
                ]
                saveMeta(item)
                emit(["taskId": task.id, "videoId": task.videoId, "mode": task.mode, "state": "done", "percent": 100, "file": file.path, "name": file.lastPathComponent, "size": size, "item": item])
            } else {
                emit(["taskId": task.id, "videoId": task.videoId, "mode": task.mode, "state": "error", "error": finalRC == 3 ? "yt-dlp failed" : "no output file was produced"])
            }
        }
        tasks[task.id] = nil
    }

    private func preparePythonBlocking() {
        guard let paths = pythonRuntimePaths() else { return }
        var err: NSError?
        startedPython = YTPythonRunner.start(withPythonHome: paths.pythonHome.path, resourcePath: paths.app.path, error: &err)
    }

    private func pythonRuntimePaths() -> (pythonHome: URL, app: URL)? {
        guard let bundleResources = Bundle.main.resourceURL else { return nil }
        let pythonHome = bundleResources.appendingPathComponent("python", isDirectory: true)
        let app = bundleResources.appendingPathComponent("app", isDirectory: true)
        let standardLibrary = pythonHome.appendingPathComponent("lib/python3.11", isDirectory: true)
        let ytDlpPackage = app.appendingPathComponent("yt_dlp", isDirectory: true)
        guard FileManager.default.fileExists(atPath: standardLibrary.path),
              FileManager.default.fileExists(atPath: ytDlpPackage.path) else { return nil }
        return (pythonHome, app)
    }

    private func emitLatestProgress(for task: YTTask) {
        guard let data = try? Data(contentsOf: task.progressPath),
              let text = String(data: data, encoding: .utf8) else { return }
        let lastLine = text.split(whereSeparator: \.isNewline).last.map(String.init)
        guard let lastLine,
              let lineData = lastLine.data(using: .utf8),
              let progress = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else { return }

        var payload: [String: Any] = [
            "taskId": task.id,
            "videoId": task.videoId,
            "mode": task.mode,
            "state": "running"
        ]
        if let percent = progress["percent"] { payload["percent"] = percent }
        if let label = progress["label"] { payload["label"] = label }
        if let speed = progress["speed"] { payload["speed"] = speed }
        if let eta = progress["eta"] { payload["eta"] = eta }
        if let filename = progress["filename"] { payload["filename"] = filename }
        emit(payload)
    }

    private func newestUsableFile(_ files: [URL], startedAt: Date) -> URL? {
        let playableExtensions: Set<String> = ["mp4", "m4v", "mov"]
        return files.filter { url in
            guard playableExtensions.contains(url.pathExtension.lowercased()) else { return false }
            let values = try? url.resourceValues(forKeys: [.creationDateKey, .fileSizeKey])
            guard let size = values?.fileSize, size > 0 else { return false }
            if let created = values?.creationDate { return created >= startedAt.addingTimeInterval(-5) }
            return true
        }.sorted { lhs, rhs in
            let leftDate = (try? lhs.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            let rightDate = (try? rhs.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            return leftDate > rightDate
        }.first
    }

    private func saveMeta(_ item: [String: Any]) {
        guard let id = item["id"] as? String else { return }
        let data = try? JSONSerialization.data(withJSONObject: item, options: [.prettyPrinted])
        try? data?.write(to: libraryDir.appendingPathComponent("\(id).json"))
    }

    private func cleanupTemp(_ task: YTTask) {
        try? FileManager.default.removeItem(at: task.progressPath)
        try? FileManager.default.removeItem(at: task.cancelPath)
    }

    private func emit(_ payload: [String: Any]) {
        guard let taskId = payload["taskId"] as? String else { return }
        let isFinal: Bool
        eventLock.lock()
        if let last = lastEventByTask[taskId], NSDictionary(dictionary: last).isEqual(to: payload) {
            eventLock.unlock()
            return
        }
        lastEventByTask[taskId] = payload
        isFinal = (payload["state"] as? String).map { ["done", "error", "cancelled"].contains($0) } ?? false
        if isFinal { lastEventByTask[taskId] = nil }
        eventLock.unlock()

        notifyListeners("progress", data: payload)
        if isFinal { notifyListeners("completed", data: payload) }
    }
}
