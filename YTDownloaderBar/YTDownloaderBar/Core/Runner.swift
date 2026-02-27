import Foundation
import Combine
import Darwin

final class Runner: ObservableObject {
    private enum StopIntent {
        case none
        case cancel
        case pause
    }

    enum ActivityPhase: String {
        case preparing
        case downloading
        case postProcessing
    }

    enum CancellationSignal: Equatable {
        case interrupt
        case terminate
        case kill
    }

    @Published private(set) var state: JobState = .idle
    @Published private(set) var activityPhase: ActivityPhase = .preparing
    @Published private(set) var progressPercent: Double = 0
    @Published private(set) var lastLine: String = ""
    @Published private(set) var eta: String = ""
    @Published private(set) var speed: String = ""

    private var process: Process?
    private var fetchProcess: Process?
    private var workerProcesses: [Process] = []
    private var cancelEscalationTargets: [Process] = []
    private var stopIntent: StopIntent = .none
    private let controlLock = NSLock()
    private let executionQueue = DispatchQueue(label: "com.fadelwaheed.ytdownloader.runner", qos: .utility)
    private let cancellationQueue = DispatchQueue(label: "com.fadelwaheed.ytdownloader.runner.cancel", qos: .utility)
    private let legacyParser = ProgressParser()
    private var streamParsers: [ObjectIdentifier: ProgressEventParser] = [:]
    private let streamParserLock = NSLock()
    private static let earlyStopMinimumSamples = 4
    private static let earlyStopErrorRateThreshold = 0.6
    private static let earlyStopConsecutiveFailureThreshold = 3
    private static let multiProcessBackoffStep: TimeInterval = 0.12
    private static let multiProcessBackoffMax: TimeInterval = 0.45
    private static let defaultCancelTerminateDelay: TimeInterval = 1.2
    private static let defaultCancelKillDelay: TimeInterval = 2.2
    private static let defaultProgressUpdateInterval: TimeInterval = 0.1
    private var redactPersonalInfo = false
    private let processArgumentsProvider: () -> [String]
    private var simulationTimer: DispatchSourceTimer?
    private var simulationCompletion: ((Result<Void, Error>) -> Void)?
    private let progressThrottleLock = NSLock()
    private var lastProgressUpdateDate: Date?
    private var pendingProgressUpdate: DispatchWorkItem?
    private let processWatchdog = RunnerProcessWatchdog.shared
    var cancelTerminateDelay: TimeInterval = Runner.defaultCancelTerminateDelay
    var cancelKillDelay: TimeInterval = Runner.defaultCancelKillDelay
    var progressUpdateMinimumInterval: TimeInterval = Runner.defaultProgressUpdateInterval
    var cancellationSignalObserver: ((CancellationSignal, pid_t) -> Void)?
    var progressStateDidUpdate: (() -> Void)?
    var eventObserver: ((ProgressEvent) -> Void)?
    var watchdogTrackedPIDCount: Int { processWatchdog.trackedCount }

    init(processArgumentsProvider: @escaping () -> [String] = { ProcessInfo.processInfo.arguments }) {
        self.processArgumentsProvider = processArgumentsProvider
        processWatchdog.cleanupStaleProcesses()
    }

    private var isUITest: Bool {
        processArgumentsProvider().contains("--uitest")
    }
    private var isUITestRealRun: Bool {
        processArgumentsProvider().contains("--uitest-real-run")
    }
    private var shouldSimulateUITestRun: Bool {
        isUITest && !isUITestRealRun
    }
    private var isUITestSlowRun: Bool {
        processArgumentsProvider().contains("--uitest-slow-run")
    }

    func cancel() {
        setStopIntent(.cancel)
        setCancelEscalationTargets(allTrackedProcesses())
        state = .canceling
        if shouldSimulateUITestRun {
            simulationTimer?.cancel()
            simulationTimer = nil
            let completion = simulationCompletion
            simulationCompletion = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                self.state = .canceled
                completion?(.failure(NSError(domain: "Runner", code: 2, userInfo: [NSLocalizedDescriptionKey: "Canceled"])))
            }
            return
        }
        broadcastCancellationSignal(.interrupt)
        cancellationQueue.asyncAfter(deadline: .now() + max(0, self.cancelTerminateDelay)) {
            guard self.currentStopIntent() == .cancel else { return }
            self.broadcastCancellationSignal(.terminate)
        }
        cancellationQueue.asyncAfter(deadline: .now() + max(0, self.cancelKillDelay)) {
            guard self.currentStopIntent() == .cancel else { return }
            self.broadcastCancellationSignal(.kill)
        }
    }

    func pause() {
        setStopIntent(.pause)
        DispatchQueue.main.async {
            self.lastLine = "Pausing..."
        }
        if shouldSimulateUITestRun {
            simulationTimer?.cancel()
            simulationTimer = nil
            let completion = simulationCompletion
            simulationCompletion = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                self.state = .paused
                completion?(.failure(NSError(domain: "Runner", code: 3, userInfo: [NSLocalizedDescriptionKey: "Paused"])))
            }
            return
        }
        let tracked = allTrackedProcesses()
        tracked.forEach { proc in
            if proc.isRunning { proc.interrupt() }
        }
    }

    func run(job: DownloadJob, tools: ToolPaths, logURL: URL, completion: @escaping (Result<Void, Error>) -> Void) {
        setStopIntent(.none)
        setCancelEscalationTargets([])
        state = .running
        activityPhase = .preparing
        progressPercent = 0
        lastLine = ""
        eta = ""
        speed = ""
        redactPersonalInfo = job.hidePersonalInformation
        streamParserLock.lock()
        streamParsers.removeAll()
        streamParserLock.unlock()
        progressThrottleLock.lock()
        pendingProgressUpdate?.cancel()
        pendingProgressUpdate = nil
        lastProgressUpdateDate = nil
        progressThrottleLock.unlock()

        if shouldSimulateUITestRun {
            simulateRun(completion: completion)
            return
        }

        executionQueue.async { [weak self] in
            guard let self else { return }
            let builder = CommandBuilder()
            let plan = builder.build(job: job, tools: tools)

            do {
                let logger = try LogWriter(logURL: logURL)
                logger.append("===== \(Date()) =====")
                logger.append("URLs: \(job.hidePersonalInformation ? "<redacted>" : job.urls.joined(separator: " "))")
                logger.append("Command: \(self.commandLogLine(planArgs: plan.args, urls: job.urls, redactPersonalInfo: job.hidePersonalInformation))")

                let emitProgress = !job.runInBackground
                if !emitProgress {
                    DispatchQueue.main.async {
                        self.lastLine = "Running in background. See log for details."
                    }
                }
                if plan.useMultiProcess {
                    self.runMultiProcess(job: job, tools: tools, plan: plan, logger: logger, emitProgress: emitProgress, completion: completion)
                } else {
                    let fallbackNoPlaylistArgs: [String]? = self.shouldFallbackToNoPlaylistSingleURL(job: job, fetchedURLs: [], stderrText: "")
                        ? plan.noPlaylistArgs + ["--"] + job.urls
                        : nil
                    self.runSingleProcess(
                        tools: tools,
                        args: plan.args + ["--"] + job.urls,
                        logger: logger,
                        emitProgress: emitProgress,
                        fallbackNoPlaylistArgs: fallbackNoPlaylistArgs,
                        completion: completion
                    )
                }
            } catch {
                self.finish(error: error, state: .error, completion: completion)
            }
        }
    }

    private func runSingleProcess(
        tools: ToolPaths,
        args: [String],
        logger: LogWriter,
        emitProgress: Bool,
        fallbackNoPlaylistArgs: [String]? = nil,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        let process = Process()
        process.executableURL = tools.ytDlp
        process.arguments = args
        process.environment = processEnvironment(for: tools)
        let pipe = Pipe()
        let readHandle = pipe.fileHandleForReading
        let sourceID = ObjectIdentifier(readHandle)
        process.standardOutput = pipe
        process.standardError = pipe
        setMainProcess(process)

        readHandle.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            self?.consumeOutputChunk(data, sourceID: sourceID, logger: logger, emitProgress: emitProgress)
        }

        process.terminationHandler = { [weak self] proc in
            guard let self else { return }
            self.processWatchdog.unregister(pid: proc.processIdentifier)
            readHandle.readabilityHandler = nil
            let remaining = readHandle.readDataToEndOfFile()
            if !remaining.isEmpty, let tail = String(data: remaining, encoding: .utf8) {
                self.consumeOutputChunk(Data(tail.utf8), sourceID: sourceID, logger: logger, emitProgress: emitProgress)
            }
            self.flushBufferedOutput(sourceID: sourceID, logger: logger, emitProgress: emitProgress)
            self.setMainProcess(nil)
            let intent = self.currentStopIntent()
            if intent == .cancel {
                self.finish(error: self.canceledError(), state: .canceled, completion: completion)
                return
            }
            if intent == .pause {
                self.finish(error: self.pausedError(), state: .paused, completion: completion)
                return
            }
            if proc.terminationStatus == 0 {
                self.finishSuccess(completion: completion)
            } else {
                if let fallbackNoPlaylistArgs {
                    logger.append("[playlist] Single-run failed for non-playlist URL in playlist mode; retrying with --no-playlist.")
                    self.runSingleProcess(
                        tools: tools,
                        args: fallbackNoPlaylistArgs,
                        logger: logger,
                        emitProgress: emitProgress,
                        fallbackNoPlaylistArgs: nil,
                        completion: completion
                    )
                    return
                }
                let err = NSError(domain: "Runner", code: Int(proc.terminationStatus), userInfo: [NSLocalizedDescriptionKey: "yt-dlp failed"])
                self.finish(error: err, state: .error, completion: completion)
            }
        }

        do {
            try process.run()
            processWatchdog.register(pid: process.processIdentifier)
            enforceStopIntentOnStart(for: process)
        } catch {
            setMainProcess(nil)
            finish(error: error, state: .error, completion: completion)
        }
    }

    private func simulateRun(completion: @escaping (Result<Void, Error>) -> Void) {
        simulationCompletion = completion
        let timer = DispatchSource.makeTimerSource(queue: .main)
        let interval = isUITestSlowRun ? 0.5 : 0.3
        let step = isUITestSlowRun ? 5.0 : 20.0
        timer.schedule(deadline: .now() + 0.2, repeating: interval)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let intent = self.currentStopIntent()
            if intent == .cancel {
                timer.cancel()
                return
            }
            if intent == .pause {
                timer.cancel()
                self.state = .paused
                self.simulationCompletion?(.failure(self.pausedError()))
                self.simulationCompletion = nil
                return
            }
            self.progressPercent = min(100, self.progressPercent + step)
            self.activityPhase = .downloading
            self.lastLine = "[download] \(Int(self.progressPercent))% of 10.00MiB at 5.00MiB/s ETA 00:00"
            if self.progressPercent >= 100 {
                timer.cancel()
                self.activityPhase = .postProcessing
                self.state = .success
                self.simulationCompletion?(.success(()))
                self.simulationCompletion = nil
            }
        }
        simulationTimer = timer
        timer.resume()
    }

    private func runMultiProcess(job: DownloadJob, tools: ToolPaths, plan: CommandPlan, logger: LogWriter, emitProgress: Bool, completion: @escaping (Result<Void, Error>) -> Void) {
        // 1) Fetch playlist URLs via flat playlist
        let fetch = Process()
        fetch.executableURL = tools.ytDlp
        fetch.arguments = plan.flatPlaylistArgs + ["--"] + job.urls
        fetch.environment = processEnvironment(for: tools)
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        fetch.standardOutput = stdoutPipe
        fetch.standardError = stderrPipe
        let stdoutHandle = stdoutPipe.fileHandleForReading
        let stderrHandle = stderrPipe.fileHandleForReading
        var stdoutData = Data()
        var stderrData = Data()
        let dataLock = NSLock()
        stdoutHandle.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { return }
            dataLock.lock()
            stdoutData.append(data)
            dataLock.unlock()
        }
        stderrHandle.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty { return }
            dataLock.lock()
            stderrData.append(data)
            dataLock.unlock()
        }
        setFetchProcess(fetch)
        do { try fetch.run() } catch {
            stdoutHandle.readabilityHandler = nil
            stderrHandle.readabilityHandler = nil
            setFetchProcess(nil)
            finish(error: error, state: .error, completion: completion)
            return
        }
        processWatchdog.register(pid: fetch.processIdentifier)
        fetch.waitUntilExit()
        processWatchdog.unregister(pid: fetch.processIdentifier)
        stdoutHandle.readabilityHandler = nil
        stderrHandle.readabilityHandler = nil
        let remainingOut = stdoutHandle.readDataToEndOfFile()
        let remainingErr = stderrHandle.readDataToEndOfFile()
        dataLock.lock()
        stdoutData.append(remainingOut)
        stderrData.append(remainingErr)
        dataLock.unlock()
        setFetchProcess(nil)
        if canceled() {
            finish(error: canceledError(), state: .canceled, completion: completion)
            return
        }
        if paused() {
            finish(error: pausedError(), state: .paused, completion: completion)
            return
        }
        guard fetch.terminationStatus == 0 else {
            let stderrText = String(data: stderrData, encoding: .utf8)?
                .split(separator: "\n")
                .suffix(3)
                .joined(separator: "\n") ?? "Unknown error"
            logger.append("[playlist] \(stderrText)")
            if shouldFallbackToNoPlaylistSingleURL(job: job, fetchedURLs: [], stderrText: stderrText) {
                logger.append("[playlist] Falling back to single-item no-playlist mode.")
                runSingleProcess(
                    tools: tools,
                    args: plan.noPlaylistArgs + ["--"] + job.urls,
                    logger: logger,
                    emitProgress: emitProgress,
                    completion: completion
                )
                return
            }
            finish(error: NSError(domain: "Runner", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to list playlist"]), state: .error, completion: completion)
            return
        }
        let urls = (String(data: stdoutData, encoding: .utf8) ?? "")
            .split(separator: "\n")
            .map { String($0) }
            .filter { !$0.isEmpty }
        if urls.isEmpty {
            let stderrText = String(data: stderrData, encoding: .utf8) ?? ""
            if shouldFallbackToNoPlaylistSingleURL(job: job, fetchedURLs: urls, stderrText: stderrText) {
                logger.append("[playlist] No playlist entries returned; falling back to single-item no-playlist mode.")
                runSingleProcess(
                    tools: tools,
                    args: plan.noPlaylistArgs + ["--"] + job.urls,
                    logger: logger,
                    emitProgress: emitProgress,
                    completion: completion
                )
                return
            }
            finish(error: NSError(domain: "Runner", code: 1, userInfo: [NSLocalizedDescriptionKey: "No playlist items"]), state: .error, completion: completion)
            return
        }

        let queue = DispatchQueue(label: "yt.multirun", qos: .userInitiated, attributes: .concurrent)
        let group = DispatchGroup()
        let semaphore = DispatchSemaphore(value: max(1, job.concurrentDownloads))
        var errors = [Error]()
        var completedCount = 0
        var failureCount = 0
        var consecutiveFailureCount = 0
        var shouldStopScheduling = false
        let errorsLock = NSLock()

        for url in urls {
            if canceled() || paused() { break }
            semaphore.wait()
            if canceled() || paused() {
                semaphore.signal()
                break
            }

            var stopRequested = false
            var backoffDelay: TimeInterval = 0
            errorsLock.lock()
            stopRequested = shouldStopScheduling
            if consecutiveFailureCount > 0 {
                backoffDelay = min(Self.multiProcessBackoffMax, Self.multiProcessBackoffStep * Double(consecutiveFailureCount))
            }
            errorsLock.unlock()

            if stopRequested {
                semaphore.signal()
                break
            }

            if backoffDelay > 0 {
                Thread.sleep(forTimeInterval: backoffDelay)
            }

            group.enter()
            queue.async { [weak self] in
                defer { semaphore.signal(); group.leave() }
                guard let self else { return }
                if self.canceled() || self.paused() { return }
                let args = plan.noPlaylistArgs + ["--", url]
                let result = self.runSync(tools: tools, args: args, logger: logger, emitProgress: emitProgress)
                errorsLock.lock()
                completedCount += 1
                if case .failure(let err) = result {
                    errors.append(err)
                    failureCount += 1
                    consecutiveFailureCount += 1
                    let errorRate = Double(failureCount) / Double(max(1, completedCount))
                    if !shouldStopScheduling,
                       completedCount >= Self.earlyStopMinimumSamples,
                       (errorRate >= Self.earlyStopErrorRateThreshold ||
                        consecutiveFailureCount >= Self.earlyStopConsecutiveFailureThreshold) {
                        shouldStopScheduling = true
                        logger.append("[playlist] Early stop: high worker error rate (\(failureCount)/\(completedCount)).")
                    }
                } else {
                    consecutiveFailureCount = 0
                }
                errorsLock.unlock()
            }
        }

        group.notify(queue: executionQueue) { [weak self] in
            guard let self else { return }
            if self.canceled() {
                self.finish(error: self.canceledError(), state: .canceled, completion: completion)
                return
            }
            if self.paused() {
                self.finish(error: self.pausedError(), state: .paused, completion: completion)
                return
            }
            if errors.isEmpty {
                self.finishSuccess(completion: completion)
            } else {
                self.finish(error: errors[0], state: .error, completion: completion)
            }
        }
    }

    private func shouldFallbackToNoPlaylistSingleURL(job: DownloadJob, fetchedURLs: [String], stderrText: String) -> Bool {
        guard job.playlistMode != .single else { return false }
        guard job.urls.count == 1, let sourceURL = job.urls.first else { return false }
        guard fetchedURLs.isEmpty else { return false }
        guard !sourceURLLooksLikePlaylist(sourceURL) else { return false }

        if stderrText.isEmpty {
            return true
        }

        let lowered = stderrText.lowercased()
        return lowered.contains("no playlist")
    }

    private func sourceURLLooksLikePlaylist(_ url: String) -> Bool {
        guard let components = URLComponents(string: url) else {
            return false
        }
        if components.path.lowercased().contains("playlist") {
            return true
        }
        return components.queryItems?.contains(where: { $0.name.caseInsensitiveCompare("list") == .orderedSame }) == true
    }

    private func runSync(tools: ToolPaths, args: [String], logger: LogWriter, emitProgress: Bool) -> Result<Void, Error> {
        let proc = Process()
        proc.executableURL = tools.ytDlp
        proc.arguments = args
        proc.environment = processEnvironment(for: tools)
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        registerWorkerProcess(proc)
        defer { unregisterWorkerProcess(proc) }
        defer { processWatchdog.unregister(pid: proc.processIdentifier) }
        do { try proc.run() } catch { return .failure(error) }
        processWatchdog.register(pid: proc.processIdentifier)
        enforceStopIntentOnStart(for: proc)
        let sourceID = ObjectIdentifier(pipe.fileHandleForReading)
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            self?.consumeOutputChunk(data, sourceID: sourceID, logger: logger, emitProgress: emitProgress)
        }
        proc.waitUntilExit()
        pipe.fileHandleForReading.readabilityHandler = nil
        let remaining = pipe.fileHandleForReading.readDataToEndOfFile()
        if !remaining.isEmpty {
            consumeOutputChunk(remaining, sourceID: sourceID, logger: logger, emitProgress: emitProgress)
        }
        flushBufferedOutput(sourceID: sourceID, logger: logger, emitProgress: emitProgress)
        if canceled() {
            return .failure(canceledError())
        }
        if paused() {
            return .failure(pausedError())
        }
        if proc.terminationStatus == 0 {
            return .success(())
        }
        return .failure(NSError(domain: "Runner", code: Int(proc.terminationStatus), userInfo: [NSLocalizedDescriptionKey: "yt-dlp failed"]))
    }

    private func consumeOutputChunk(_ data: Data, sourceID: ObjectIdentifier, logger: LogWriter, emitProgress: Bool) {
        guard !data.isEmpty else { return }
        let events = appendEvents(data: data, sourceID: sourceID)
        for event in events {
            if emitProgress {
                handleOutputEvent(event, logger: logger)
            } else {
                handleRawEvent(event, logger: logger)
            }
        }
    }

    private func flushBufferedOutput(sourceID: ObjectIdentifier, logger: LogWriter, emitProgress: Bool) {
        let events = flushEvents(sourceID: sourceID)
        for event in events {
            if emitProgress {
                handleOutputEvent(event, logger: logger)
            } else {
                handleRawEvent(event, logger: logger)
            }
        }
    }

    private func appendEvents(data: Data, sourceID: ObjectIdentifier) -> [ProgressEvent] {
        streamParserLock.lock()
        defer { streamParserLock.unlock() }
        let parser: ProgressEventParser
        if let existing = streamParsers[sourceID] {
            parser = existing
        } else {
            let created = ProgressEventParser()
            streamParsers[sourceID] = created
            parser = created
        }
        return parser.append(data: data)
    }

    private func flushEvents(sourceID: ObjectIdentifier) -> [ProgressEvent] {
        streamParserLock.lock()
        defer { streamParserLock.unlock() }
        guard let parser = streamParsers.removeValue(forKey: sourceID) else { return [] }
        return parser.flushRemaining()
    }

    private func handleOutputEvent(_ event: ProgressEvent, logger: LogWriter) {
        eventObserver?(event)
        let line = eventLogLine(event)
        if redactPersonalInfo {
            logger.append("[redacted output]")
            if let update = legacyParser.parse(line: line) {
                updateProgressState {
                    self.activityPhase = .downloading
                    if let p = update.percent { self.progressPercent = p }
                    if let e = update.eta { self.eta = e }
                    if let s = update.speed { self.speed = s }
                    self.lastLine = "Download progress updated."
                }
            } else {
                updateProgressState {
                    self.lastLine = "Download output redacted."
                }
            }
            return
        }

        logger.append(line)
        switch event {
        case .download(let payload):
            updateProgressState {
                self.activityPhase = .downloading
                if let p = payload.percent { self.progressPercent = p }
                if let e = payload.eta { self.eta = e }
                if let s = payload.speed { self.speed = s }
                self.lastLine = payload.rawLine
            }
        case .postProcess(let payload):
            updateProgressState {
                self.activityPhase = .postProcessing
                if let s = payload.speed { self.speed = s }
                self.lastLine = payload.raw
            }
        case .metadata(let metadata):
            clearPendingProgressUpdate()
            updateMainState {
                self.lastLine = metadata
            }
        case .raw(let raw):
            if let update = legacyParser.parse(line: raw) {
                updateProgressState {
                    self.activityPhase = .downloading
                    if let p = update.percent { self.progressPercent = p }
                    if let e = update.eta { self.eta = e }
                    if let s = update.speed { self.speed = s }
                    self.lastLine = update.rawLine
                }
            } else {
                clearPendingProgressUpdate()
                updateMainState {
                    if self.looksLikePostProcessing(raw) {
                        self.activityPhase = .postProcessing
                    }
                    self.lastLine = raw
                }
            }
        }
    }

    private func handleRawEvent(_ event: ProgressEvent, logger: LogWriter) {
        eventObserver?(event)
        let line = eventLogLine(event)
        if redactPersonalInfo {
            logger.append("[redacted output]")
            clearPendingProgressUpdate()
            updateMainState {
                self.lastLine = "Background output redacted."
            }
            return
        }
        logger.append(line)
        clearPendingProgressUpdate()
        updateMainState {
            self.lastLine = line
        }
    }

    private func eventLogLine(_ event: ProgressEvent) -> String {
        switch event {
        case .download(let payload):
            return payload.rawLine
        case .postProcess(let payload):
            return payload.raw
        case .metadata(let metadata):
            return metadata
        case .raw(let raw):
            return raw
        }
    }

    private func updateMainState(_ updates: @escaping () -> Void) {
        if Thread.isMainThread {
            updates()
        } else {
            DispatchQueue.main.sync(execute: updates)
        }
    }

    private func updateProgressState(_ updates: @escaping () -> Void) {
        let minimumInterval = max(0, progressUpdateMinimumInterval)
        guard minimumInterval > 0 else {
            updateMainState {
                updates()
                self.progressStateDidUpdate?()
            }
            return
        }

        let now = Date()
        progressThrottleLock.lock()
        let elapsed = now.timeIntervalSince(lastProgressUpdateDate ?? .distantPast)
        if elapsed >= minimumInterval && pendingProgressUpdate == nil {
            lastProgressUpdateDate = now
            progressThrottleLock.unlock()
            updateMainState {
                updates()
                self.progressStateDidUpdate?()
            }
            return
        }

        let remaining = max(0, minimumInterval - elapsed)
        pendingProgressUpdate?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.updateMainState {
                updates()
                self.progressStateDidUpdate?()
            }
            self.progressThrottleLock.lock()
            self.lastProgressUpdateDate = Date()
            self.pendingProgressUpdate = nil
            self.progressThrottleLock.unlock()
        }
        pendingProgressUpdate = workItem
        progressThrottleLock.unlock()
        DispatchQueue.main.asyncAfter(deadline: .now() + remaining, execute: workItem)
    }

    private func commandLogLine(planArgs: [String], urls: [String], redactPersonalInfo: Bool) -> String {
        guard !redactPersonalInfo else {
            return "yt-dlp [redacted]"
        }
        return "yt-dlp \(planArgs.joined(separator: " ")) -- \(urls.joined(separator: " "))"
    }

    private func canceledError() -> NSError {
        NSError(domain: "Runner", code: 2, userInfo: [NSLocalizedDescriptionKey: "Canceled"])
    }

    private func pausedError() -> NSError {
        NSError(domain: "Runner", code: 3, userInfo: [NSLocalizedDescriptionKey: "Paused"])
    }

    private func finishSuccess(completion: @escaping (Result<Void, Error>) -> Void) {
        flushPendingProgressUpdateIfNeeded()
        setStopIntent(.none)
        setCancelEscalationTargets([])
        DispatchQueue.main.async {
            self.activityPhase = .postProcessing
            self.state = .success
            completion(.success(()))
        }
    }

    private func finish(error: Error, state: JobState, completion: @escaping (Result<Void, Error>) -> Void) {
        flushPendingProgressUpdateIfNeeded()
        if state != .canceled {
            setStopIntent(.none)
            setCancelEscalationTargets([])
        }
        DispatchQueue.main.async {
            self.state = state
            completion(.failure(error))
        }
    }

    private func setStopIntent(_ value: StopIntent) {
        controlLock.lock()
        stopIntent = value
        controlLock.unlock()
    }

    private func currentStopIntent() -> StopIntent {
        controlLock.lock()
        let value = stopIntent
        controlLock.unlock()
        return value
    }

    private func canceled() -> Bool {
        currentStopIntent() == .cancel
    }

    private func paused() -> Bool {
        currentStopIntent() == .pause
    }

    private func setMainProcess(_ newValue: Process?) {
        controlLock.lock()
        process = newValue
        controlLock.unlock()
    }

    private func setFetchProcess(_ newValue: Process?) {
        controlLock.lock()
        fetchProcess = newValue
        controlLock.unlock()
    }

    private func setCancelEscalationTargets(_ newValue: [Process]) {
        controlLock.lock()
        cancelEscalationTargets = newValue
        controlLock.unlock()
    }

    private func appendCancelEscalationTarget(_ process: Process) {
        controlLock.lock()
        let targetID = ObjectIdentifier(process)
        if !cancelEscalationTargets.contains(where: { ObjectIdentifier($0) == targetID }) {
            cancelEscalationTargets.append(process)
        }
        controlLock.unlock()
    }

    private func registerWorkerProcess(_ process: Process) {
        controlLock.lock()
        workerProcesses.append(process)
        controlLock.unlock()
    }

    private func unregisterWorkerProcess(_ process: Process) {
        controlLock.lock()
        let target = ObjectIdentifier(process)
        workerProcesses.removeAll { ObjectIdentifier($0) == target }
        controlLock.unlock()
    }

    private func allTrackedProcesses() -> [Process] {
        controlLock.lock()
        let current = process
        let fetch = fetchProcess
        let workers = workerProcesses
        controlLock.unlock()
        return [current, fetch].compactMap { $0 } + workers
    }

    private func allCancellationTargets() -> [Process] {
        controlLock.lock()
        let current = process
        let fetch = fetchProcess
        let workers = workerProcesses
        let snapshotTargets = cancelEscalationTargets
        controlLock.unlock()

        var unique = [ObjectIdentifier: Process]()
        for candidate in [current, fetch].compactMap({ $0 }) + workers + snapshotTargets {
            unique[ObjectIdentifier(candidate)] = candidate
        }
        return Array(unique.values)
    }

    private func processEnvironment(for tools: ToolPaths) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        var pathSegments = [String]()
        pathSegments.append(tools.ytDlp.deletingLastPathComponent().path)
        if let ffmpeg = tools.ffmpeg {
            pathSegments.append(ffmpeg.deletingLastPathComponent().path)
        }
        if let aria2c = tools.aria2c {
            pathSegments.append(aria2c.deletingLastPathComponent().path)
        }
        if let deno = tools.deno {
            pathSegments.append(deno.deletingLastPathComponent().path)
        }
        if let node = tools.node {
            pathSegments.append(node.deletingLastPathComponent().path)
        }
        let uniqueSegments = Array(NSOrderedSet(array: pathSegments.compactMap { $0.isEmpty ? nil : $0 })) as? [String] ?? []
        let existingPATH = env["PATH"] ?? ""
        env["PATH"] = (uniqueSegments + [existingPATH]).joined(separator: ":")
        return env
    }

    private func looksLikePostProcessing(_ line: String) -> Bool {
        let lower = line.lowercased()
        return lower.contains("merging formats") ||
            lower.contains("post-process") ||
            lower.contains("extractaudio") ||
            lower.contains("embedding thumbnail") ||
            lower.contains("fixing")
    }

    private func sendCancellationSignal(_ signal: CancellationSignal, to process: Process) {
        let pid = process.processIdentifier
        let isRunning = process.isRunning
        if isRunning, pid > 0 {
            switch signal {
            case .interrupt:
                kill(pid, SIGINT)
            case .terminate:
                kill(pid, SIGTERM)
            case .kill:
                kill(pid, SIGKILL)
            }
        }
        cancellationSignalObserver?(signal, pid)
    }

    private func broadcastCancellationSignal(_ signal: CancellationSignal) {
        allCancellationTargets().forEach { process in
            sendCancellationSignal(signal, to: process)
        }
    }

    private func enforceStopIntentOnStart(for process: Process) {
        switch currentStopIntent() {
        case .none:
            return
        case .pause:
            sendCancellationSignal(.interrupt, to: process)
        case .cancel:
            appendCancelEscalationTarget(process)
            sendCancellationSignal(.interrupt, to: process)
        }
    }

    private func clearPendingProgressUpdate() {
        progressThrottleLock.lock()
        pendingProgressUpdate?.cancel()
        pendingProgressUpdate = nil
        lastProgressUpdateDate = nil
        progressThrottleLock.unlock()
    }

    private func flushPendingProgressUpdateIfNeeded() {
        var pending: DispatchWorkItem?
        progressThrottleLock.lock()
        pending = pendingProgressUpdate
        pendingProgressUpdate = nil
        lastProgressUpdateDate = nil
        progressThrottleLock.unlock()

        guard let pending else { return }
        if Thread.isMainThread {
            pending.perform()
        } else {
            DispatchQueue.main.sync {
                pending.perform()
            }
        }
    }

}

final class RunnerProcessWatchdog {
    static let shared = RunnerProcessWatchdog()

    private let lock = NSLock()
    private let stateURL: URL
    private let fileManager: FileManager

    var trackedCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return loadTrackedPIDsLocked().count
    }

    init(fileManager: FileManager = .default, stateURL: URL? = nil) {
        self.fileManager = fileManager
        if let stateURL {
            self.stateURL = stateURL
        } else {
            let baseDirectory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
                .appendingPathComponent("YTDownloaderBar", isDirectory: true)
                .appendingPathComponent("runtime", isDirectory: true)
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
                    .appendingPathComponent("YTDownloaderBar-runtime", isDirectory: true)
            self.stateURL = baseDirectory.appendingPathComponent("runner-watchdog-pids.json")
        }
    }

    func register(pid: pid_t) {
        guard pid > 0 else { return }
        lock.lock()
        var tracked = loadTrackedPIDsLocked()
        tracked.insert(pid)
        saveTrackedPIDsLocked(tracked)
        lock.unlock()
    }

    func unregister(pid: pid_t) {
        guard pid > 0 else { return }
        lock.lock()
        var tracked = loadTrackedPIDsLocked()
        tracked.remove(pid)
        saveTrackedPIDsLocked(tracked)
        lock.unlock()
    }

    func cleanupStaleProcesses() {
        lock.lock()
        let tracked = loadTrackedPIDsLocked()
        saveTrackedPIDsLocked([])
        lock.unlock()

        for pid in tracked {
            terminateIfLikelyYtDlpProcess(pid: pid)
        }
    }

    private func terminateIfLikelyYtDlpProcess(pid: pid_t) {
        guard pid > 0 else { return }
        guard kill(pid, 0) == 0 else { return }

        _ = Darwin.kill(pid, SIGTERM)
        usleep(200_000)
        if kill(pid, 0) == 0 {
            _ = Darwin.kill(pid, SIGKILL)
        }
    }

    private func loadTrackedPIDsLocked() -> Set<pid_t> {
        guard let data = try? Data(contentsOf: stateURL) else { return [] }
        guard let decoded = try? JSONDecoder().decode([Int32].self, from: data) else { return [] }
        return Set(decoded.map { pid_t($0) })
    }

    private func saveTrackedPIDsLocked(_ pids: Set<pid_t>) {
        let directory = stateURL.deletingLastPathComponent()
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let payload = Array(pids.map { Int32($0) }).sorted()
        guard let data = try? JSONEncoder().encode(payload) else { return }
        try? data.write(to: stateURL, options: Data.WritingOptions.atomic)
    }
}
