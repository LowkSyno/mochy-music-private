import UIKit
import Vision

// A playlist from a photo: the iPhone itself looks at what's in the picture (Apple's Vision, nothing is sent anywhere)
// and says it in a few words, which then go to the same place a typed vibe does.

enum PhotoVibe {
    /// labels that say nothing about a mood
    private static let dull: Set<String> = [
        "structure", "material", "people", "adult", "object", "machine", "consumer electronics", "computer", "computer monitor", "document",
        "screenshot", "container", "textile", "wood processed", "raw glass", "conveyance", "housewares", "furniture", "interior room", "clothing",
        "portal", "printed page", "liquid", "food", "utensil", "tableware", "land", "outdoor", "plant", "optical equipment", "frame", "handwriting",
    ]

    /// "beach, sunset, ocean at night", or nil when there's nothing to go on
    static func words(in image: UIImage) async -> String? {
        guard let cg = image.cgImage else { return nil }
        let labels: [String] = await Task.detached(priority: .userInitiated) {
            let request = VNClassifyImageRequest()
            guard (try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])) != nil else { return [] }
            return (request.results ?? []).filter { $0.confidence > 0.25 }.sorted { $0.confidence > $1.confidence }.map(\.identifier)
        }.value
        let shades = RePalette.colors(of: image)
        let light = shades.isEmpty ? 0.5 : shades.map(\.brightness).reduce(0, +) / Double(shades.count)
        return line(labels, light: light)
    }

    static func line(_ labels: [String], light: Double) -> String? {
        var kept: [String] = []
        for label in labels.map({ $0.replacingOccurrences(of: "_", with: " ").lowercased() }) where !dull.contains(label) {
            // "blue sky" already says "sky"
            if !kept.contains(where: { $0.contains(label) || label.contains($0) }) { kept.append(label) }
            if kept.count == 4 { break }
        }
        guard !kept.isEmpty else { return nil }
        let night = light < 0.22 && !kept.contains { $0.contains("night") }
        return kept.joined(separator: ", ") + (night ? " at night" : "")
    }
}
