import XCTest
@testable import StopItCore

final class ScheduleWindowTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(day: Int = 15, hour: Int, minute: Int) -> Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 7
        components.day = day
        components.hour = hour
        components.minute = minute
        return calendar.date(from: components)!
    }

    func testOvernightWindowMatchesEveningAndEarlyMorning() {
        let window = ScheduleWindow(startMinute: 23 * 60, endMinute: 7 * 60)
        XCTAssertTrue(window.contains(date(hour: 23, minute: 0), calendar: calendar))
        XCTAssertTrue(window.contains(date(hour: 23, minute: 59), calendar: calendar))
        XCTAssertTrue(window.contains(date(hour: 0, minute: 0), calendar: calendar))
        XCTAssertTrue(window.contains(date(hour: 3, minute: 30), calendar: calendar))
        XCTAssertTrue(window.contains(date(hour: 6, minute: 59), calendar: calendar))
        XCTAssertFalse(window.contains(date(hour: 7, minute: 0), calendar: calendar))
        XCTAssertFalse(window.contains(date(hour: 12, minute: 0), calendar: calendar))
        XCTAssertFalse(window.contains(date(hour: 22, minute: 59), calendar: calendar))
    }

    func testSameDayWindow() {
        let window = ScheduleWindow(startMinute: 9 * 60, endMinute: 17 * 60)
        XCTAssertTrue(window.contains(date(hour: 12, minute: 0), calendar: calendar))
        XCTAssertFalse(window.contains(date(hour: 8, minute: 59), calendar: calendar))
        XCTAssertFalse(window.contains(date(hour: 17, minute: 0), calendar: calendar))
    }

    func testEqualWindowMeansAllDay() {
        let window = ScheduleWindow(startMinute: 0, endMinute: 0)
        XCTAssertTrue(window.isAllDay)
        XCTAssertTrue(window.contains(date(hour: 4, minute: 12), calendar: calendar))
        XCTAssertNil(window.nextStart(after: date(hour: 4, minute: 12), calendar: calendar))
    }

    func testNextStartRollsToTomorrowWhenPastStart() {
        let window = ScheduleWindow(startMinute: 23 * 60, endMinute: 7 * 60)

        let lateEvening = date(day: 15, hour: 23, minute: 30)
        let nextFromLate = window.nextStart(after: lateEvening, calendar: calendar)
        XCTAssertEqual(nextFromLate, date(day: 16, hour: 23, minute: 0))

        let earlyMorning = date(day: 15, hour: 2, minute: 0)
        let nextFromMorning = window.nextStart(after: earlyMorning, calendar: calendar)
        XCTAssertEqual(nextFromMorning, date(day: 15, hour: 23, minute: 0))
    }

    func testMinuteClamping() {
        let window = ScheduleWindow(startMinute: -100, endMinute: 99_999)
        XCTAssertEqual(window.startMinute, 0)
        XCTAssertEqual(window.endMinute, 24 * 60 - 1)
    }
}

final class EnforcementPolicyTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(hour: Int, minute: Int) -> Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 7
        components.day = 15
        components.hour = hour
        components.minute = minute
        return calendar.date(from: components)!
    }

    private func policy(
        enabled: Bool = true,
        mode: RunMode = .always,
        window: ScheduleWindow = ScheduleWindow(startMinute: 23 * 60, endMinute: 7 * 60),
        power: PowerCondition = .any,
        pauseUntil: Date? = nil
    ) -> EnforcementPolicy {
        EnforcementPolicy(
            isEnabled: enabled,
            mode: mode,
            window: window,
            powerCondition: power,
            pauseUntil: pauseUntil
        )
    }

    func testDisabledGuardNeverEnforces() {
        let decision = policy(enabled: false).decision(now: date(hour: 12, minute: 0), power: .onAC, calendar: calendar)
        XCTAssertEqual(decision, .disabled)
    }

    func testPauseWinsOverEverything() {
        let until = date(hour: 15, minute: 0)
        let decision = policy(pauseUntil: until).decision(now: date(hour: 12, minute: 0), power: .onBattery, calendar: calendar)
        XCTAssertEqual(decision, .paused(until: until))
    }

    func testExpiredPauseIsIgnored() {
        let decision = policy(pauseUntil: date(hour: 9, minute: 0))
            .decision(now: date(hour: 12, minute: 0), power: .onAC, calendar: calendar)
        XCTAssertEqual(decision, .enforce)
    }

    func testScheduleBlocksOutsideWindow() {
        let decision = policy(mode: .scheduled)
            .decision(now: date(hour: 12, minute: 0), power: .onAC, calendar: calendar)
        XCTAssertEqual(decision, .outsideSchedule(nextStart: date(hour: 23, minute: 0)))
    }

    func testScheduleAllowsInsideOvernightWindow() {
        let decision = policy(mode: .scheduled)
            .decision(now: date(hour: 1, minute: 30), power: .onAC, calendar: calendar)
        XCTAssertEqual(decision, .enforce)
    }

    func testChargingConditionBlocksOnBattery() {
        let decision = policy(power: .chargingOnly)
            .decision(now: date(hour: 12, minute: 0), power: .onBattery, calendar: calendar)
        XCTAssertEqual(decision, .waitingForPower)
    }

    func testChargingConditionBlocksWhenPowerUnknown() {
        let decision = policy(power: .chargingOnly)
            .decision(now: date(hour: 12, minute: 0), power: .unknown, calendar: calendar)
        XCTAssertEqual(decision, .waitingForPower)
    }

    func testAlwaysModeEnforcesOnBatteryWithAnyPowerCondition() {
        let decision = policy()
            .decision(now: date(hour: 12, minute: 0), power: .onBattery, calendar: calendar)
        XCTAssertEqual(decision, .enforce)
    }
}

final class SettingsTests: XCTestCase {
    func testRoundTrip() {
        var settings = StopItSettings()
        settings.appMode = .custom
        settings.schedule = .scheduled
        settings.window = ScheduleWindow(startMinute: 20 * 60 + 15, endMinute: 6 * 60 + 45)
        settings.powerCondition = .chargingOnly
        settings.sweepInterval = 7
        settings.blockedFeatureIDs = ["spotlight", "dictation"]
        settings.pauseUntil = Date(timeIntervalSince1970: 1_800_000_000)

        let data = try! JSONEncoder().encode(settings)
        let decoded = try! JSONDecoder().decode(StopItSettings.self, from: data)
        XCTAssertEqual(decoded, settings)
    }

    func testPartialJSONFallsBackToDefaults() throws {
        let data = Data(#"{"appMode":"stopAll"}"#.utf8)
        let decoded = try JSONDecoder().decode(StopItSettings.self, from: data)
        XCTAssertEqual(decoded.appMode, .stopAll)
        XCTAssertEqual(decoded.schedule, StopItSettings().schedule)
        XCTAssertEqual(decoded.window, StopItSettings().window)
        XCTAssertEqual(decoded.blockedFeatureIDs, FeatureCatalog.recommended)
    }

    func testLegacySettingsMigrateToCustomMode() throws {
        let json = #"{"guardEnabled":true,"mode":"always","enabledRuleIDs":["spotlight-indexer","photo-analysis"],"sweepInterval":4}"#
        let decoded = try JSONDecoder().decode(StopItSettings.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.appMode, .custom)
        XCTAssertEqual(decoded.schedule, .always)
        XCTAssertEqual(decoded.blockedFeatureIDs, ["spotlight", "photos"])
        XCTAssertEqual(decoded.sweepInterval, 4)
    }

    func testModesMapToBlockedRules() {
        var settings = StopItSettings()

        settings.appMode = .off
        XCTAssertTrue(settings.blockedRuleIDs.isEmpty)
        XCTAssertFalse(settings.isEnabled)

        settings.appMode = .stopAll
        XCTAssertEqual(settings.blockedRuleIDs, ServiceCatalog.stoppableRuleIDs)

        settings.appMode = .custom
        settings.blockedFeatureIDs = ["dictation"]
        XCTAssertEqual(settings.blockedRuleIDs, ["dictation", "speech-recognition"])
    }

    func testCustomModeCanAllowEverything() {
        let settings = StopItSettings(appMode: .custom, blockedFeatureIDs: [])
        XCTAssertTrue(settings.blockedRuleIDs.isEmpty)
        XCTAssertTrue(settings.isEnabled)
    }
}

final class FlapGuardTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testRepeatedKillsTriggerCooldown() {
        var guardrail = FlapGuard(window: 60, limit: 3, cooldown: 120)

        XCTAssertTrue(guardrail.record(kills: ["siri-actions"], now: start).isEmpty)
        XCTAssertTrue(guardrail.record(kills: ["siri-actions"], now: start.addingTimeInterval(2)).isEmpty)
        XCTAssertEqual(
            guardrail.record(kills: ["siri-actions"], now: start.addingTimeInterval(4)),
            ["siri-actions"]
        )

        XCTAssertTrue(guardrail.skipSet(at: start.addingTimeInterval(5)).contains("siri-actions"))
        XCTAssertNotNil(guardrail.remaining(for: "siri-actions", at: start.addingTimeInterval(5)))

        guardrail.prune(now: start.addingTimeInterval(200))
        XCTAssertTrue(guardrail.skipSet(at: start.addingTimeInterval(200)).isEmpty)
        XCTAssertNil(guardrail.remaining(for: "siri-actions", at: start.addingTimeInterval(200)))
    }

    func testSpreadOutKillsDoNotTriggerCooldown() {
        var guardrail = FlapGuard(window: 60, limit: 3, cooldown: 120)
        for offset in [0.0, 70.0, 140.0, 210.0] {
            guardrail.record(kills: ["analytics"], now: start.addingTimeInterval(offset))
        }
        XCTAssertTrue(guardrail.skipSet(at: start.addingTimeInterval(211)).isEmpty)
    }

    func testDifferentRulesDoNotShareCooldowns() {
        var guardrail = FlapGuard(window: 60, limit: 2, cooldown: 60)
        guardrail.record(kills: ["a"], now: start)
        guardrail.record(kills: ["a"], now: start)
        XCTAssertTrue(guardrail.skipSet(at: start).contains("a"))
        XCTAssertFalse(guardrail.skipSet(at: start).contains("b"))
    }
}

final class ServiceCatalogTests: XCTestCase {
    func testIdentifiersAreUnique() {
        let ids = ServiceCatalog.allRules.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
    }

    func testExecutablesAreUniqueAndNotEmpty() {
        var owners: [String: String] = [:]
        for rule in ServiceCatalog.allRules {
            XCTAssertFalse(rule.executables.isEmpty, "\(rule.id) has no executables")
            for executable in rule.executables {
                XCTAssertFalse(executable.trimmingCharacters(in: .whitespaces).isEmpty)
                let key = executable.lowercased()
                if let owner = owners[key] {
                    XCTFail("\(executable) is listed by both \(owner) and \(rule.id)")
                }
                owners[key] = rule.id
            }
        }
    }

    func testRuleLookupIsCaseInsensitive() {
        XCTAssertEqual(ServiceCatalog.rule(matchingProcessName: "MTLCOMPILERSERVICE")?.id, "shader-compilers")
        XCTAssertEqual(ServiceCatalog.rule(matchingProcessName: "mdworker")?.id, "spotlight-indexer")
        XCTAssertNil(ServiceCatalog.rule(matchingProcessName: "launchd"))
        XCTAssertNil(ServiceCatalog.rule(matchingProcessName: "definitely-not-a-service"))
    }

    func testNoRuleTargetsAProtectedProcess() {
        for rule in ServiceCatalog.allRules {
            for executable in rule.executables {
                XCTAssertFalse(
                    ServiceCatalog.protectedNames.contains(executable.lowercased()),
                    "\(rule.id) targets protected process \(executable)"
                )
            }
        }
    }

    func testEveryCategoryHasRules() {
        for category in ServiceCategory.allCases {
            XCTAssertTrue(
                ServiceCatalog.allRules.contains { $0.category == category },
                "\(category) has no rules"
            )
        }
    }

    func testFeaturesCoverEveryStoppableRule() {
        let featureRules = Set(FeatureCatalog.all.flatMap(\.ruleIDs))
        XCTAssertEqual(featureRules, ServiceCatalog.stoppableRuleIDs)

        for feature in FeatureCatalog.all {
            XCTAssertFalse(feature.ruleIDs.isEmpty, "\(feature.id) has no rules")
            for ruleID in feature.ruleIDs {
                XCTAssertNotNil(ServiceCatalog.rule(withID: ruleID), "unknown rule \(ruleID) in \(feature.id)")
            }
        }
    }

    func testFeaturesAreUniqueAndRecommendedExists() {
        let ids = FeatureCatalog.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertFalse(FeatureCatalog.recommended.isEmpty)
        XCTAssertTrue(FeatureCatalog.recommended.isSubset(of: Set(ids)))
    }

    func testNoFeatureBlocksASystemOnlyRule() {
        for feature in FeatureCatalog.all {
            for ruleID in feature.ruleIDs {
                XCTAssertEqual(
                    ServiceCatalog.rule(withID: ruleID)?.systemOwned,
                    false,
                    "\(feature.id) includes system-owned \(ruleID)"
                )
            }
        }
    }

    func testDictationKeepsItsSpeechModelsInTheSameGroup() {
        XCTAssertEqual(
            Set(FeatureCatalog.feature(withID: "dictation")?.ruleIDs ?? []),
            ["dictation", "speech-recognition"]
        )
        XCTAssertFalse(
            FeatureCatalog.feature(withID: "siri")?.ruleIDs.contains("speech-recognition") ?? true,
            "speech models must stay with dictation so Siri can be stopped without breaking voice typing"
        )
    }

    func testDefaultRulesExist() {
        for id in ServiceCatalog.defaultEnabledRuleIDs {
            XCTAssertNotNil(ServiceCatalog.rule(withID: id), "unknown default rule \(id)")
        }
    }
}

final class SafetyTests: XCTestCase {
    func testSweeperWithNoRulesDoesNothing() {
        let result = Sweeper.run(rules: [])
        XCTAssertTrue(result.hits.isEmpty)
        XCTAssertEqual(result.terminatedCount, 0)
    }

    func testTerminatorRefusesPidOne() {
        let outcome = ProcessTerminator.terminate(pid: 1)
        XCTAssertEqual(outcome.error, .notPermitted)
        XCTAssertTrue(ProcessTerminator.isAlive(1))
    }

    func testTerminatorRefusesItself() {
        let outcome = ProcessTerminator.terminate(pid: getpid())
        XCTAssertEqual(outcome.error, .notPermitted)
    }

    func testScannerCanSeeItself() {
        let me = ProcessScanner.info(for: getpid())
        XCTAssertNotNil(me)
        XCTAssertEqual(me?.uid, getuid())
    }

    func testScannerIsPopulatedAndReportsOwners() {
        let all = ProcessScanner.all()
        XCTAssertFalse(all.isEmpty)
        XCTAssertTrue(all.contains { $0.pid == getpid() && $0.uid == getuid() })
        XCTAssertTrue(all.allSatisfy { !$0.name.isEmpty })
        // System-owned processes must be visible so they can be reported, and pid 1 skipped.
        XCTAssertTrue(all.contains { $0.uid != getuid() })
        XCTAssertNil(ProcessScanner.info(for: 1))
        XCTAssertFalse(all.contains { $0.pid == 1 })
    }

    func testSweeperStopsAProcessItOwns() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stopit-selftest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let victimName = "stopit-selftest-victim"
        let victimURL = directory.appendingPathComponent(victimName)
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/bin/sleep"), to: victimURL)

        let process = Process()
        process.executableURL = victimURL
        process.arguments = ["30"]
        try process.run()
        defer { if process.isRunning { process.terminate() } }

        // Wait for the child to show up in the scanner before sweeping.
        let deadline = Date().addingTimeInterval(3)
        var visible = false
        while Date() < deadline {
            if ProcessScanner.all().contains(where: { $0.pid == process.processIdentifier }) {
                visible = true
                break
            }
            usleep(50_000)
        }
        XCTAssertTrue(visible, "test victim never appeared in the process scan")

        let rule = ServiceRule(
            id: "test-victim",
            displayName: "Test victim",
            executables: [victimName],
            category: .spotlight,
            detail: "Test-only rule for the spawned victim process."
        )

        let result = Sweeper.run(rules: [rule])
        XCTAssertEqual(result.terminatedCount, 1)
        XCTAssertTrue(result.hits.contains { $0.pid == process.processIdentifier && $0.status == .terminated })
        process.waitUntilExit()
        XCTAssertFalse(process.isRunning)
    }

    func testSkippedRulesAreLeftAlone() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stopit-skip-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let victimName = "stopit-skip-victim"
        let victimURL = directory.appendingPathComponent(victimName)
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/bin/sleep"), to: victimURL)

        let process = Process()
        process.executableURL = victimURL
        process.arguments = ["30"]
        try process.run()
        defer { if process.isRunning { process.terminate() } }

        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline, !ProcessScanner.all().contains(where: { $0.pid == process.processIdentifier }) {
            usleep(50_000)
        }

        let rule = ServiceRule(
            id: "test-skip-victim",
            displayName: "Test skip victim",
            executables: [victimName],
            category: .spotlight,
            detail: "Test-only rule for cooldown behaviour."
        )

        let skipped = Sweeper.run(rules: [rule], skipRuleIDs: [rule.id])
        XCTAssertEqual(skipped.terminatedCount, 0)
        XCTAssertTrue(skipped.hits.isEmpty)
        XCTAssertTrue(ProcessTerminator.isAlive(process.processIdentifier))

        let killed = Sweeper.run(rules: [rule])
        XCTAssertEqual(killed.terminatedCount, 1)
        process.waitUntilExit()
    }

    func testCandidateFilterOnlyResolvesPotentialMatches() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stopit-filter-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let sleeperURL = directory.appendingPathComponent("stopit-filter-sleeper")
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/bin/sleep"), to: sleeperURL)
        let sleeper = Process()
        sleeper.executableURL = sleeperURL
        sleeper.arguments = ["30"]
        try sleeper.run()
        defer { if sleeper.isRunning { sleeper.terminate() } }

        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline, !ProcessScanner.all().contains(where: { $0.pid == sleeper.processIdentifier }) {
            usleep(50_000)
        }

        XCTAssertTrue(
            ProcessScanner.all(candidateNames: ["stopit-filter-sleeper"])
                .contains { $0.pid == sleeper.processIdentifier }
        )
        XCTAssertTrue(ProcessScanner.all(candidateNames: ["definitely-no-match"]).isEmpty)
    }

    func testSweepIgnoresProcessesThatDoNotExist() {
        let ghost = ServiceRule(
            id: "test-ghost",
            displayName: "Ghost",
            executables: ["stopit-nonexistent-test-process"],
            category: .spotlight,
            detail: "Test-only rule that never matches a real process."
        )
        let result = Sweeper.run(rules: [ghost])
        XCTAssertTrue(result.hits.isEmpty)
        XCTAssertEqual(result.terminatedCount, 0)
    }
}
