import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

struct PersistedDownloadJob {
    let job: DownloadJob
    let state: DownloadJobLifecycleState
    let attemptCount: Int
    let lastError: String?
    let updatedAt: Date
}

enum DownloadJobStoreError: Error {
    case openFailed
    case prepareFailed
    case stepFailed
    case decodeFailed
    case invalidTransition(from: DownloadJobLifecycleState, to: DownloadJobLifecycleState)
}

final class DownloadJobStore {
    private var db: OpaquePointer?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let queue = DispatchQueue(label: "com.fadelwaheed.ytdownloader.jobstore")

    init(databaseURL: URL) throws {
        try FileManager.default.createDirectory(
            at: databaseURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        if sqlite3_open_v2(databaseURL.path, &db, SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) != SQLITE_OK {
            throw DownloadJobStoreError.openFailed
        }
        try migrate()
    }

    deinit {
        sqlite3_close(db)
    }

    func enqueue(_ job: DownloadJob) throws {
        var queued = job
        queued.lifecycleState = .queued
        let payload = try encode(job: redactForStorageIfNeeded(queued))
        let now = Date().timeIntervalSince1970
        let sql = """
        INSERT OR REPLACE INTO jobs(id, created_at, updated_at, state, attempt_count, last_error, payload_json)
        VALUES (?, ?, ?, ?, ?, ?, ?);
        """
        try queue.sync {
            let stmt = try prepare(sql: sql)
            defer { sqlite3_finalize(stmt) }
            bindText(stmt, index: 1, value: queued.id.uuidString)
            sqlite3_bind_double(stmt, 2, queued.createdAt.timeIntervalSince1970)
            sqlite3_bind_double(stmt, 3, now)
            bindText(stmt, index: 4, value: DownloadJobLifecycleState.queued.rawValue)
            sqlite3_bind_int(stmt, 5, 0)
            sqlite3_bind_null(stmt, 6)
            bindText(stmt, index: 7, value: payload)
            guard sqlite3_step(stmt) == SQLITE_DONE else { throw DownloadJobStoreError.stepFailed }
        }
        try recordEvent(jobID: job.id, type: "enqueued", payload: nil)
    }

    func updateState(jobID: UUID, state: DownloadJobLifecycleState, lastError: String?) throws {
        let sql = "UPDATE jobs SET state = ?, last_error = ?, updated_at = ? WHERE id = ?;"
        let now = Date().timeIntervalSince1970
        try queue.sync {
            if let currentState = try fetchState(jobID: jobID),
               !isValidTransition(from: currentState, to: state) {
                throw DownloadJobStoreError.invalidTransition(from: currentState, to: state)
            }
            let stmt = try prepare(sql: sql)
            defer { sqlite3_finalize(stmt) }
            bindText(stmt, index: 1, value: state.rawValue)
            if let lastError {
                bindText(stmt, index: 2, value: lastError)
            } else {
                sqlite3_bind_null(stmt, 2)
            }
            sqlite3_bind_double(stmt, 3, now)
            bindText(stmt, index: 4, value: jobID.uuidString)
            guard sqlite3_step(stmt) == SQLITE_DONE else { throw DownloadJobStoreError.stepFailed }
        }
        try recordEvent(jobID: jobID, type: "state:\(state.rawValue)", payload: lastError)
    }

    func incrementAttempt(jobID: UUID) throws {
        let sql = "UPDATE jobs SET attempt_count = attempt_count + 1, updated_at = ? WHERE id = ?;"
        let now = Date().timeIntervalSince1970
        try queue.sync {
            let stmt = try prepare(sql: sql)
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_double(stmt, 1, now)
            bindText(stmt, index: 2, value: jobID.uuidString)
            guard sqlite3_step(stmt) == SQLITE_DONE else { throw DownloadJobStoreError.stepFailed }
        }
        try queue.sync {
            let stmt = try prepare(sql: "INSERT INTO job_attempts(job_id, attempted_at, state) VALUES (?, ?, ?);")
            defer { sqlite3_finalize(stmt) }
            bindText(stmt, index: 1, value: jobID.uuidString)
            sqlite3_bind_double(stmt, 2, now)
            bindText(stmt, index: 3, value: "started")
            guard sqlite3_step(stmt) == SQLITE_DONE else { throw DownloadJobStoreError.stepFailed }
        }
    }

    func delete(jobID: UUID) throws {
        let jobIDText = jobID.uuidString
        try queue.sync {
            try executeDelete(sql: "DELETE FROM job_events WHERE job_id = ?;", jobID: jobIDText)
            try executeDelete(sql: "DELETE FROM job_attempts WHERE job_id = ?;", jobID: jobIDText)
            try executeDelete(sql: "DELETE FROM jobs WHERE id = ?;", jobID: jobIDText)
        }
    }

    func deleteAll() throws {
        try queue.sync {
            try execute(sql: "DELETE FROM job_events;")
            try execute(sql: "DELETE FROM job_attempts;")
            try execute(sql: "DELETE FROM jobs;")
        }
    }

    func fetchPendingJobs() throws -> [PersistedDownloadJob] {
        let sql = """
        SELECT payload_json, state, attempt_count, last_error, updated_at
        FROM jobs
        WHERE state IN ('queued', 'fetchingInfo', 'preparing', 'downloading', 'postprocessing')
        ORDER BY created_at ASC;
        """
        return try queue.sync {
            let stmt = try prepare(sql: sql)
            defer { sqlite3_finalize(stmt) }
            var items: [PersistedDownloadJob] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let payloadCStr = sqlite3_column_text(stmt, 0),
                      let stateCStr = sqlite3_column_text(stmt, 1),
                      let payloadData = String(cString: payloadCStr).data(using: .utf8),
                      let state = DownloadJobLifecycleState(rawValue: String(cString: stateCStr))
                else {
                    throw DownloadJobStoreError.decodeFailed
                }
                var job = try decoder.decode(DownloadJob.self, from: payloadData)
                job.lifecycleState = state
                let attemptCount = Int(sqlite3_column_int(stmt, 2))
                let lastError = sqlite3_column_text(stmt, 3).map { String(cString: $0) }
                let updatedAt = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 4))
                items.append(
                    PersistedDownloadJob(
                        job: job,
                        state: state,
                        attemptCount: attemptCount,
                        lastError: lastError,
                        updatedAt: updatedAt
                    )
                )
            }
            return items
        }
    }

    func fetchTelemetryCounters() throws -> [String: Int] {
        try queue.sync {
            let stmt = try prepare(sql: "SELECT name, count FROM telemetry_counters;")
            defer { sqlite3_finalize(stmt) }
            var output: [String: Int] = [:]
            while sqlite3_step(stmt) == SQLITE_ROW {
                guard let nameCStr = sqlite3_column_text(stmt, 0) else { continue }
                output[String(cString: nameCStr)] = Int(sqlite3_column_int(stmt, 1))
            }
            return output
        }
    }

    func incrementTelemetryCounter(named name: String) throws {
        let sql = """
        INSERT INTO telemetry_counters(name, count) VALUES (?, 1)
        ON CONFLICT(name) DO UPDATE SET count = count + 1;
        """
        try queue.sync {
            let stmt = try prepare(sql: sql)
            defer { sqlite3_finalize(stmt) }
            bindText(stmt, index: 1, value: name)
            guard sqlite3_step(stmt) == SQLITE_DONE else { throw DownloadJobStoreError.stepFailed }
        }
    }

    func upsertEngineUpdateState(channel: EngineChannel, version: String, etag: String?) throws {
        let sql = """
        INSERT INTO engine_update_state(channel, version, etag, updated_at)
        VALUES (?, ?, ?, ?)
        ON CONFLICT(channel) DO UPDATE SET version = excluded.version, etag = excluded.etag, updated_at = excluded.updated_at;
        """
        let now = Date().timeIntervalSince1970
        try queue.sync {
            let stmt = try prepare(sql: sql)
            defer { sqlite3_finalize(stmt) }
            bindText(stmt, index: 1, value: channel.rawValue)
            bindText(stmt, index: 2, value: version)
            if let etag {
                bindText(stmt, index: 3, value: etag)
            } else {
                sqlite3_bind_null(stmt, 3)
            }
            sqlite3_bind_double(stmt, 4, now)
            guard sqlite3_step(stmt) == SQLITE_DONE else { throw DownloadJobStoreError.stepFailed }
        }
    }

    func fetchEngineETag(channel: EngineChannel) throws -> String? {
        try queue.sync {
            let stmt = try prepare(sql: "SELECT etag FROM engine_update_state WHERE channel = ? LIMIT 1;")
            defer { sqlite3_finalize(stmt) }
            bindText(stmt, index: 1, value: channel.rawValue)
            guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
            return sqlite3_column_text(stmt, 0).map { String(cString: $0) }
        }
    }

    private func recordEvent(jobID: UUID, type: String, payload: String?) throws {
        let sql = "INSERT INTO job_events(job_id, created_at, event_type, payload) VALUES (?, ?, ?, ?);"
        let now = Date().timeIntervalSince1970
        try queue.sync {
            let stmt = try prepare(sql: sql)
            defer { sqlite3_finalize(stmt) }
            bindText(stmt, index: 1, value: jobID.uuidString)
            sqlite3_bind_double(stmt, 2, now)
            bindText(stmt, index: 3, value: type)
            if let payload {
                bindText(stmt, index: 4, value: payload)
            } else {
                sqlite3_bind_null(stmt, 4)
            }
            guard sqlite3_step(stmt) == SQLITE_DONE else { throw DownloadJobStoreError.stepFailed }
        }
    }

    private func encode(job: DownloadJob) throws -> String {
        let data = try encoder.encode(job)
        guard let json = String(data: data, encoding: .utf8) else {
            throw DownloadJobStoreError.decodeFailed
        }
        return json
    }

    private func redactForStorageIfNeeded(_ job: DownloadJob) -> DownloadJob {
        var redacted = job
        let hadCookies = redacted.cookiesFilePath != nil
        let hadExtraArguments = !redacted.extraYtDlpArguments.isEmpty
        let hadProxyPassword = !(redacted.proxyPassword ?? "").isEmpty
        let hadCustomHeaders = !(redacted.customHTTPHeaders ?? "").isEmpty

        // Proxy credentials are always treated as ephemeral and never persisted.
        redacted.proxyPassword = ""
        // Custom request headers can contain auth tokens and must never be persisted.
        redacted.customHTTPHeaders = nil

        if job.hidePersonalInformation {
            redacted.cookiesFilePath = nil
            redacted.extraYtDlpArguments = ""
        }

        redacted.redactedSecretsForPersistence = hadProxyPassword || hadCustomHeaders || (job.hidePersonalInformation && (hadCookies || hadExtraArguments))
        return redacted
    }

    private func prepare(sql: String) throws -> OpaquePointer? {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            throw DownloadJobStoreError.prepareFailed
        }
        return stmt
    }

    private func executeDelete(sql: String, jobID: String) throws {
        let stmt = try prepare(sql: sql)
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, index: 1, value: jobID)
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw DownloadJobStoreError.stepFailed
        }
    }

    private func execute(sql: String) throws {
        let stmt = try prepare(sql: sql)
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw DownloadJobStoreError.stepFailed
        }
    }

    private func fetchState(jobID: UUID) throws -> DownloadJobLifecycleState? {
        let stmt = try prepare(sql: "SELECT state FROM jobs WHERE id = ? LIMIT 1;")
        defer { sqlite3_finalize(stmt) }
        bindText(stmt, index: 1, value: jobID.uuidString)
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        guard let stateCStr = sqlite3_column_text(stmt, 0) else {
            throw DownloadJobStoreError.decodeFailed
        }
        return DownloadJobLifecycleState(rawValue: String(cString: stateCStr))
    }

    private func isValidTransition(from current: DownloadJobLifecycleState, to next: DownloadJobLifecycleState) -> Bool {
        if current == next {
            return true
        }
        switch current {
        case .queued:
            // Fast runs can skip intermediate persistence phases.
            return [.fetchingInfo, .preparing, .downloading, .postprocessing, .completed, .failed, .canceled, .blocked].contains(next)
        case .fetchingInfo:
            return [.preparing, .downloading, .postprocessing, .completed, .blocked, .failed, .canceled, .queued].contains(next)
        case .preparing:
            return [.downloading, .postprocessing, .completed, .failed, .canceled, .queued].contains(next)
        case .downloading:
            return [.postprocessing, .completed, .failed, .canceled, .queued].contains(next)
        case .postprocessing:
            return [.completed, .failed, .canceled, .queued].contains(next)
        case .completed:
            return false
        case .failed:
            return [.queued, .canceled, .blocked].contains(next)
        case .canceled:
            return [.queued].contains(next)
        case .blocked:
            return [.queued, .canceled].contains(next)
        }
    }

    private func bindText(_ statement: OpaquePointer?, index: Int32, value: String) {
        sqlite3_bind_text(statement, index, value, -1, SQLITE_TRANSIENT)
    }

    private func migrate() throws {
        let statements = [
            """
            CREATE TABLE IF NOT EXISTS jobs(
                id TEXT PRIMARY KEY,
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL,
                state TEXT NOT NULL,
                attempt_count INTEGER NOT NULL,
                last_error TEXT,
                payload_json TEXT NOT NULL
            );
            """,
            """
            CREATE TABLE IF NOT EXISTS job_attempts(
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                job_id TEXT NOT NULL,
                attempted_at REAL NOT NULL,
                state TEXT
            );
            """,
            """
            CREATE TABLE IF NOT EXISTS job_events(
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                job_id TEXT NOT NULL,
                created_at REAL NOT NULL,
                event_type TEXT NOT NULL,
                payload TEXT
            );
            """,
            """
            CREATE TABLE IF NOT EXISTS engine_update_state(
                channel TEXT PRIMARY KEY,
                version TEXT,
                etag TEXT,
                updated_at REAL NOT NULL
            );
            """,
            """
            CREATE TABLE IF NOT EXISTS telemetry_counters(
                name TEXT PRIMARY KEY,
                count INTEGER NOT NULL DEFAULT 0
            );
            """
        ]
        for sql in statements {
            guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
                throw DownloadJobStoreError.stepFailed
            }
        }
    }
}
