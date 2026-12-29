import AVFoundation
import Observation

/// What the thing you're listening on looks like, guessed from its name and how it's joined, or picked by hand.
/// Android's OutputLook.
enum OutputLook: String, CaseIterable, Identifiable {
    case phone, stems, stemsPro, bigCups, buds, headphones, wired, speaker, car, tv, dac

    var id: String { rawValue }

    var label: String {
        switch self {
        case .phone: return "iPhone"
        case .stems: return "AirPods"
        case .stemsPro: return "AirPods Pro"
        case .bigCups: return "AirPods Max"
        case .buds: return "Earbuds"
        case .headphones: return "Headphones"
        case .wired: return "Wired"
        case .speaker: return "Speaker"
        case .car: return "Car"
        case .tv: return "TV"
        case .dac: return "USB DAC"
        }
    }

    /// Apple's own symbols; the first one this iOS knows is used
    var symbols: [String] {
        switch self {
        case .phone: return ["iphone"]
        case .stems: return ["airpods", "earbuds"]
        case .stemsPro: return ["airpods.pro", "airpodspro", "earbuds"]
        case .bigCups: return ["airpods.max", "airpodsmax", "headphones"]
        case .buds: return ["earbuds", "headphones"]
        case .headphones: return ["headphones"]
        case .wired: return ["earpods", "headphones"]
        case .speaker: return ["hifispeaker.fill", "hifispeaker"]
        case .car: return ["car.fill"]
        case .tv: return ["tv.fill", "tv"]
        case .dac: return ["cable.connector", "headphones"]
        }
    }

    /// how it's joined to the phone
    enum Join { case phone, wired, usb, hdmi, carplay, airplay, bluetooth }

    private static let carWords: Set<String> = [
        "car", "auto", "carplay", "handsfree", "uconnect", "sync", "mylink", "intellilink", "bluelink", "entune", "mmi", "idrive", "comand", "mbux",
        "bmw", "audi", "vw", "volkswagen", "toyota", "honda", "ford", "nissan", "mazda", "hyundai", "kia", "tesla", "volvo", "skoda", "seat", "opel",
        "renault", "peugeot", "citroen", "dacia", "fiat", "jeep", "dodge", "chevrolet", "gmc", "subaru", "lexus", "acura", "infiniti", "mercedes", "suzuki",
        "mitsubishi", "porsche", "mini", "cupra",
    ]
    private static let budWords = ["buds", "pods", "earphone", "in-ear", "wf-", "liberty", "earfun", "ear (", "tour pro", "tws", "airdots"]
    private static let headphoneWords = ["wh-", "headphone", "over-ear", "quietcomfort", "studio pro", "solo", "momentum", "tune 7", "live 6", "live 7",
                                         "space one", "space q", "headset", "crusher"]
    private static let speakerWords = ["flip", "charge", "boombox", "soundlink", "soundcore motion", "sonos", "homepod", "echo", "marshall", "megaboom",
                                       "wonderboom", "srs-", "partybox", "xtreme", "clip", "speaker"]

    static func guess(name: String, join: Join) -> OutputLook {
        let low = name.lowercased()
        let words = Set(low.components(separatedBy: CharacterSet.alphanumerics.inverted))
        switch join {
        case .phone: return .phone
        case .wired: return .wired
        case .usb: return low.contains("headset") || low.contains("earpods") ? .wired : .dac
        case .hdmi: return .tv
        case .carplay: return .car
        case .airplay: return speakerWords.contains { low.contains($0) } ? .speaker : words.contains("tv") ? .tv : .speaker
        case .bluetooth: break
        }
        if low.contains("airpods max") { return .bigCups }
        if low.contains("airpods pro") { return .stemsPro }
        if low.contains("airpods") { return .stems }
        if headphoneWords.contains(where: { low.contains($0) }) { return .headphones }
        if budWords.contains(where: { low.contains($0) }) { return .buds }
        if speakerWords.contains(where: { low.contains($0) }) { return .speaker }
        if !words.isDisjoint(with: carWords) { return .car }
        if words.contains("tv") { return .tv }
        return .headphones
    }
}

/// What the music is coming out of right now. iOS tells apps its name and kind, but not how full its battery is.
@MainActor
@Observable
final class OutputNow {
    static let shared = OutputNow()
    private static let key = "rp.outputLooks"

    private(set) var name = ""
    private(set) var join: OutputLook.Join = .phone
    /// the icons picked by hand, by device name
    private var picked: [String: String]
    @ObservationIgnored private var watching: NSObjectProtocol?

    var onPhone: Bool { join == .phone }
    var look: OutputLook { pickedLook ?? OutputLook.guess(name: name, join: join) }
    var pickedLook: OutputLook? { onPhone ? nil : picked[name].flatMap { OutputLook(rawValue: $0) } }
    var title: String { onPhone ? "iPhone" : name }

    private init() {
        picked = UserDefaults.standard.dictionary(forKey: Self.key) as? [String: String] ?? [:]
        read()
        watching = NotificationCenter.default.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.read() }
        }
    }

    func read() {
        let output = AVAudioSession.sharedInstance().currentRoute.outputs.first
        let found: OutputLook.Join
        switch output?.portType {
        case .some(.bluetoothA2DP), .some(.bluetoothLE), .some(.bluetoothHFP): found = .bluetooth
        case .some(.headphones), .some(.lineOut): found = .wired
        case .some(.usbAudio): found = .usb
        case .some(.HDMI): found = .hdmi
        case .some(.airPlay): found = .airplay
        case .some(.carAudio): found = .carplay
        default: found = .phone
        }
        if join != found { join = found }
        let title = output?.portName ?? ""
        if name != title { name = title }
    }

    /// this device's own icon, remembered; nil goes back to guessing
    func pick(_ look: OutputLook?) {
        guard !onPhone, !name.isEmpty else { return }
        picked[name] = look?.rawValue
        UserDefaults.standard.set(picked, forKey: Self.key)
    }
}
