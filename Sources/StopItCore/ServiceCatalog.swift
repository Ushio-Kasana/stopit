import Foundation

/// A group of macOS background services that share a purpose.
public enum ServiceCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case spotlight
    case siriSpeech
    case media
    case cloud
    case intelligence
    case telemetry
    case developer
    case appStore

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .spotlight: return "Spotlight & indexing"
        case .siriSpeech: return "Siri & speech"
        case .media: return "Photos & media analysis"
        case .cloud: return "iCloud & cloud sync"
        case .intelligence: return "Apple Intelligence"
        case .telemetry: return "Telemetry & advertising"
        case .developer: return "Developer tooling"
        case .appStore: return "App Store"
        }
    }

    public var symbol: String {
        switch self {
        case .spotlight: return "magnifyingglass"
        case .siriSpeech: return "waveform"
        case .media: return "photo.on.rectangle.angled"
        case .cloud: return "icloud"
        case .intelligence: return "brain.head.profile"
        case .telemetry: return "chart.bar.doc.horizontal"
        case .developer: return "hammer"
        case .appStore: return "bag"
        }
    }

    public var summary: String {
        switch self {
        case .spotlight: return "File and app-content indexers that hammer CPU and disk."
        case .siriSpeech: return "Voice recognition, dictation and Siri model services."
        case .media: return "Photo library analysis and video/vision decoding."
        case .cloud: return "iCloud Drive, CloudKit and background transfers."
        case .intelligence: return "On-device model runtime for Apple Intelligence."
        case .telemetry: return "Usage analytics, diagnostics and ad identifiers."
        case .developer: return "Xcode and shader compilers that spin up on their own."
        case .appStore: return "Background App Store checks and commerce agents."
        }
    }
}

/// One killable background service, expressed as the process names it runs under.
public struct ServiceRule: Identifiable, Hashable, Sendable {
    public let id: String
    public let displayName: String
    /// Executable basenames exactly as they appear in `ps -Ao comm`.
    public let executables: [String]
    public let category: ServiceCategory
    /// The service normally runs as root, so STOPit can list but not signal it.
    public let systemOwned: Bool
    public let defaultEnabled: Bool
    public let detail: String
    public let caution: String?

    public init(
        id: String,
        displayName: String,
        executables: [String],
        category: ServiceCategory,
        systemOwned: Bool = false,
        defaultEnabled: Bool = true,
        detail: String,
        caution: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.executables = executables
        self.category = category
        self.systemOwned = systemOwned
        self.defaultEnabled = defaultEnabled
        self.detail = detail
        self.caution = caution
    }
}

public enum RulePreset: String, CaseIterable, Identifiable, Sendable {
    case overnight
    case aggressive
    case none

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .overnight: return "Overnight"
        case .aggressive: return "Everything safe"
        case .none: return "None"
        }
    }

    public var detail: String {
        switch self {
        case .overnight: return "Indexing, Siri, photo analysis, iCloud and telemetry"
        case .aggressive: return "Adds developer tools, App Store agents and opt-in extras"
        case .none: return "Turn every rule off"
        }
    }
}

public enum ServiceCatalog {

    /// Processes STOPit refuses to signal even if a rule somehow lists them.
    /// These are system-critical: killing them logs you out, breaks audio, or worse.
    public static let protectedNames: Set<String> = [
        "launchd", "kernel_task", "windowserver", "loginwindow", "logind",
        "watchdogd", "powerd", "configd", "notifyd", "distnoted", "cfprefsd",
        "securityd", "securityd_system", "authd", "opendirectoryd", "tccd", "trustd",
        "coreaudiod", "runningboardd", "launchservicesd", "lsd", "systemstats",
        "diskarbitrationd", "fseventsd", "apfsd", "syspolicyd", "amfid",
        "mdnsresponder", "mdnsresponderhelper", "airportd", "bluetoothd", "bluetoothuserd",
        "usereventagent", "dock", "finder", "systemuiserver", "controlcenter",
        "backupd", "filecoordinationd", "logd", "logd_helper", "diagnosticd",
        "coreservicesd", "coreauthd", "coreautha", "symptomsd", "nehelper",
        "neagent", "networkserviceproxy", "networkd", "remoted", "sharingd",
    ]

    public static let allRules: [ServiceRule] = [
        // MARK: Spotlight & indexing

        ServiceRule(
            id: "spotlight-indexer",
            displayName: "Spotlight index workers",
            executables: ["mdworker", "mdworker_shared", "mdworker_shortcuts"],
            category: .spotlight,
            detail: "Crawl your files to build the Spotlight index. Usually the biggest CPU/disk hog after an update or a big import."
        ),
        ServiceRule(
            id: "spotlight-bulk-import",
            displayName: "Spotlight bulk import",
            executables: ["mdbulkimport"],
            category: .spotlight,
            detail: "Re-imports large folders (Xcode, iCloud Drive, external drives) into the index."
        ),
        ServiceRule(
            id: "spotlight-knowledge",
            displayName: "Spotlight knowledge index",
            executables: ["spotlightknowledged", "spotlightknowledged.updater"],
            category: .spotlight,
            detail: "Builds the on-device knowledge index behind search suggestions."
        ),
        ServiceRule(
            id: "corespotlight",
            displayName: "App content indexing",
            executables: ["corespotlightd", "managedcorespotlightd"],
            category: .spotlight,
            detail: "Indexes Mail, Notes, Messages and third-party app content for search."
        ),
        ServiceRule(
            id: "spotlight-server",
            displayName: "Spotlight metadata server",
            executables: ["mds", "mds_stores"],
            category: .spotlight,
            systemOwned: true,
            defaultEnabled: false,
            detail: "The privileged index server. Runs as root, so STOPit lists it but cannot signal it."
        ),

        // MARK: Siri & speech

        ServiceRule(
            id: "siri-actions",
            displayName: "Siri action runner",
            executables: ["siriactionsd"],
            category: .siriSpeech,
            detail: "Executes Siri shortcut actions in the background."
        ),
        ServiceRule(
            id: "siri-assistant",
            displayName: "Siri assistant daemon",
            executables: ["assistantd", "assistant_cdmd"],
            category: .siriSpeech,
            detail: "Keeps Siri's language and context models warm so it can answer instantly."
        ),
        ServiceRule(
            id: "siri-knowledge",
            displayName: "Siri inference",
            executables: ["siriknowledged", "siriinferenced", "Siri AI"],
            category: .siriSpeech,
            detail: "On-device inference for Siri suggestions and Apple Intelligence replies."
        ),
        ServiceRule(
            id: "speech-recognition",
            displayName: "Speech recognition",
            executables: [
                "corespeechd", "corespeechd_system",
                "localspeechrecognition", "com.apple.siri.embeddedspeech",
            ],
            category: .siriSpeech,
            detail: "Voice-to-text models that spin up for Siri, Voice Control and dictation."
        ),
        ServiceRule(
            id: "speech-maintenance",
            displayName: "Speech model maintenance",
            executables: ["speechmaintenanced"],
            category: .siriSpeech,
            detail: "Downloads and compiles speech, voice and language assets in the background."
        ),
        ServiceRule(
            id: "dictation",
            displayName: "Dictation input method",
            executables: ["DictationIM"],
            category: .siriSpeech,
            defaultEnabled: false,
            detail: "The dictation input method. Normal typing is unaffected if this stops.",
            caution: "Dictation stops working while the guard runs."
        ),

        // MARK: Photos & media analysis

        ServiceRule(
            id: "photo-analysis",
            displayName: "Photos analysis",
            executables: ["photoanalysisd"],
            category: .media,
            detail: "Face, scene and object analysis for your Photos library. Heavy on CPU and GPU."
        ),
        ServiceRule(
            id: "media-analysis",
            displayName: "Media & vision analysis",
            executables: ["mediaanalysisd", "VTDecoderXPCService"],
            category: .media,
            detail: "Vision and video analysis used by Photos, Spotlight and Messages previews."
        ),
        ServiceRule(
            id: "photo-library",
            displayName: "Photos library agent",
            executables: ["photolibraryd", "cloudphotod"],
            category: .media,
            detail: "Library maintenance and iCloud Photos sync helpers."
        ),

        // MARK: iCloud & cloud sync

        ServiceRule(
            id: "icloud-drive",
            displayName: "iCloud Drive sync",
            executables: ["bird", "com.apple.CloudDocs.iCloudDriveFileProvider"],
            category: .cloud,
            detail: "Uploads and downloads iCloud Drive documents.",
            caution: "iCloud Drive sync pauses while the guard runs."
        ),
        ServiceRule(
            id: "cloudkit",
            displayName: "CloudKit & account sync",
            executables: ["cloudd", "itunescloudd"],
            category: .cloud,
            detail: "Account and CloudKit sync for iCloud-enabled apps and Apple Music."
        ),
        ServiceRule(
            id: "background-downloads",
            displayName: "Background downloads",
            executables: ["nsurlsessiond"],
            category: .cloud,
            detail: "Handles background URLSession transfers for Apple and third-party apps.",
            caution: "Large downloads may pause and resume later."
        ),
        ServiceRule(
            id: "file-provider",
            displayName: "Third-party file sync",
            executables: ["fileproviderd"],
            category: .cloud,
            systemOwned: true,
            defaultEnabled: false,
            detail: "File provider host for Dropbox/OneDrive-style cloud folders. Root-owned."
        ),

        // MARK: Apple Intelligence

        ServiceRule(
            id: "apple-intelligence",
            displayName: "Apple Intelligence runtime",
            executables: [
                "generativeexperiencesd", "modelcatalogd", "modelmanagerd",
                "intelligenceplatformd", "intelligenceflowd", "privatecloudcomputed",
                "knowledge-agent",
            ],
            category: .intelligence,
            defaultEnabled: false,
            detail: "On-device model runtime behind Writing Tools, summaries, Genmoji and Image Playground.",
            caution: "Apple Intelligence features stop responding while the guard runs."
        ),

        // MARK: Telemetry & advertising

        ServiceRule(
            id: "analytics",
            displayName: "Apple analytics",
            executables: ["analyticsd", "audioanalyticsd", "inputanalyticsd", "cloudtelemetryd"],
            category: .telemetry,
            detail: "Collects usage and diagnostics telemetry and uploads it when idle."
        ),
        ServiceRule(
            id: "ad-services",
            displayName: "Ad privacy services",
            executables: ["adprivacyd", "adid"],
            category: .telemetry,
            detail: "Advertising identifier and ad attribution services."
        ),
        ServiceRule(
            id: "diagnostics",
            displayName: "Diagnostics upload",
            executables: ["SubmitDiagInfo", "diagnostics_agent", "osanalyticshelper"],
            category: .telemetry,
            defaultEnabled: false,
            detail: "Uploads crash and diagnostic reports to Apple."
        ),

        // MARK: Developer tooling

        ServiceRule(
            id: "xcode-index",
            displayName: "Xcode indexer",
            executables: ["SourceKitService", "com.apple.dt.SKAgent"],
            category: .developer,
            defaultEnabled: false,
            detail: "SourceKit index builds for Xcode projects. Very heavy while Xcode is open.",
            caution: "Xcode completion and jump-to-definition degrade while the guard runs."
        ),
        ServiceRule(
            id: "shader-compilers",
            displayName: "Shader & model compilers",
            executables: ["MTLCompilerService", "ANECompilerService"],
            category: .developer,
            defaultEnabled: false,
            detail: "Metal shader and Neural Engine model compilers that spin up on demand.",
            caution: "Apps that compile shaders or models at launch may stall."
        ),

        // MARK: App Store

        ServiceRule(
            id: "app-store",
            displayName: "App Store agent",
            executables: ["appstoreagent", "commerce"],
            category: .appStore,
            defaultEnabled: false,
            detail: "Background App Store update checks and commerce agents.",
            caution: "Automatic app updates pause while the guard runs."
        ),
    ]

    public static let defaultEnabledRuleIDs: Set<String> = Set(
        allRules.filter(\.defaultEnabled).map(\.id)
    )

    public static func ruleIDs(for preset: RulePreset) -> Set<String> {
        switch preset {
        case .none:
            return []
        case .overnight:
            return defaultEnabledRuleIDs
        case .aggressive:
            return Set(allRules.filter { !$0.systemOwned }.map(\.id))
        }
    }

    public static func rule(withID id: String) -> ServiceRule? {
        allRules.first { $0.id == id }
    }

    /// Case-insensitive executable lookup, used for tests and custom rule lists.
    public static func rule(matchingProcessName name: String, in rules: [ServiceRule] = allRules) -> ServiceRule? {
        let target = name.lowercased()
        return rules.first { rule in
            rule.executables.contains { $0.lowercased() == target }
        }
    }
}
