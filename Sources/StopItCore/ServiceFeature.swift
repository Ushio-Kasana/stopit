import Foundation

/// A capability the user thinks in terms of ("Dictation", "Spotlight indexing"),
/// mapped onto the processes that implement it. Ticking a feature means those
/// processes are kept stopped.
public struct ServiceFeature: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let symbol: String
    public let summary: String
    /// What the user loses while this feature is blocked.
    public let impact: String
    public let ruleIDs: [String]

    public init(
        id: String,
        title: String,
        symbol: String,
        summary: String,
        impact: String,
        ruleIDs: [String]
    ) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.summary = summary
        self.impact = impact
        self.ruleIDs = ruleIDs
    }
}

public enum FeatureCatalog {

    /// Ordered the way the main window lists them: daily annoyances first.
    public static let all: [ServiceFeature] = [
        ServiceFeature(
            id: "spotlight",
            title: "Spotlight indexing",
            symbol: "magnifyingglass",
            summary: "Crawls your files and app content to build search indexes.",
            impact: "Search gets slower and Finder stops matching file contents until the index catches up.",
            ruleIDs: [
                "spotlight-indexer", "spotlight-bulk-import",
                "spotlight-knowledge", "corespotlight",
            ]
        ),
        ServiceFeature(
            id: "siri",
            title: "Siri & suggestions",
            symbol: "waveform",
            summary: "Siri action runner, assistant daemon, inference and model upkeep.",
            impact: "Siri suggestions stop updating and answers take longer to start.",
            ruleIDs: [
                "siri-actions", "siri-assistant",
                "siri-knowledge", "speech-maintenance",
            ]
        ),
        ServiceFeature(
            id: "dictation",
            title: "Dictation & voice typing",
            symbol: "mic",
            summary: "Voice typing plus the speech-recognition models it needs.",
            impact: "Dictation and Siri voice input stop working while blocked.",
            ruleIDs: ["dictation", "speech-recognition"]
        ),
        ServiceFeature(
            id: "photos",
            title: "Photos & media analysis",
            symbol: "photo.on.rectangle.angled",
            summary: "Face, scene and video analysis for Photos, Messages and search.",
            impact: "New photos stop being analysed; Memories and people detection pause.",
            ruleIDs: ["photo-analysis", "media-analysis", "photo-library"]
        ),
        ServiceFeature(
            id: "icloud",
            title: "iCloud & cloud sync",
            symbol: "icloud",
            summary: "iCloud Drive, CloudKit and background transfers.",
            impact: "Drive, Photos and app data stop syncing until you unblock it.",
            ruleIDs: ["icloud-drive", "cloudkit", "background-downloads"]
        ),
        ServiceFeature(
            id: "telemetry",
            title: "Telemetry & ads",
            symbol: "chart.bar.doc.horizontal",
            summary: "Apple usage analytics, ad identifiers and diagnostics uploads.",
            impact: "Nothing you can see — reports and ad identifiers are simply not collected.",
            ruleIDs: ["analytics", "ad-services", "diagnostics"]
        ),
        ServiceFeature(
            id: "intelligence",
            title: "Apple Intelligence",
            symbol: "brain.head.profile",
            summary: "On-device model runtime behind Writing Tools, summaries and Genmoji.",
            impact: "Apple Intelligence features stop responding while blocked.",
            ruleIDs: ["apple-intelligence"]
        ),
        ServiceFeature(
            id: "xcode",
            title: "Xcode indexing",
            symbol: "hammer",
            summary: "SourceKit index builds that run whenever Xcode is open.",
            impact: "Xcode completion and jump-to-definition get slower.",
            ruleIDs: ["xcode-index"]
        ),
        ServiceFeature(
            id: "shaders",
            title: "Shader & model compilers",
            symbol: "square.stack.3d.up",
            summary: "Metal shader and Neural Engine compilers that spin up on demand.",
            impact: "Games and ML apps that compile shaders or models at launch may stall.",
            ruleIDs: ["shader-compilers"]
        ),
        ServiceFeature(
            id: "appstore",
            title: "App Store agents",
            symbol: "bag",
            summary: "Background App Store update checks and commerce agents.",
            impact: "Automatic app updates pause while blocked.",
            ruleIDs: ["app-store"]
        ),
    ]

    /// A sensible custom selection: the everyday background work most people
    /// never want running while they use the Mac.
    public static let recommended: Set<String> = [
        "spotlight", "siri", "photos", "icloud", "telemetry",
    ]

    public static func feature(withID id: String) -> ServiceFeature? {
        all.first { $0.id == id }
    }

    /// Expands blocked features into concrete (stoppable) rule IDs.
    public static func ruleIDs(for featureIDs: Set<String>) -> Set<String> {
        let rules = all
            .filter { featureIDs.contains($0.id) }
            .flatMap(\.ruleIDs)
        return Set(rules).intersection(ServiceCatalog.stoppableRuleIDs)
    }

    /// Used when migrating settings that stored individual rule IDs.
    public static func featureIDs(forRuleIDs ruleIDs: Set<String>) -> Set<String> {
        Set(
            all.filter { !Set($0.ruleIDs).isDisjoint(with: ruleIDs) }
                .map(\.id)
        )
    }

    public static func features(containing ruleID: String) -> [ServiceFeature] {
        all.filter { $0.ruleIDs.contains(ruleID) }
    }
}
