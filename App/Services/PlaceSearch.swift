import Foundation
import MapKit
import SquadKit

/// Searches Apple Maps. No account or API key needed, and no location permission:
/// results are biased to the region Maps picks for the device.
@MainActor
final class PlaceSearch: ObservableObject {
    @Published var query = ""
    @Published private(set) var results: [PlaceOption] = []
    @Published private(set) var isSearching = false
    @Published private(set) var errorText: String?

    private var task: Task<Void, Never>?

    func search() {
        task?.cancel()
        let text = query.trimmingCharacters(in: .whitespaces)
        guard text.count >= 2 else {
            results = []
            return
        }
        task = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            self?.isSearching = true
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = text
            request.resultTypes = [.pointOfInterest, .address]
            do {
                let response = try await MKLocalSearch(request: request).start()
                guard !Task.isCancelled else { return }
                self?.results = response.mapItems.prefix(15).map(PlaceSearch.option(from:))
                self?.errorText = nil
            } catch {
                guard !Task.isCancelled else { return }
                self?.results = []
                self?.errorText = "No matches"
            }
            self?.isSearching = false
        }
    }

    static func option(from item: MKMapItem) -> PlaceOption {
        let name = item.name ?? "Place"
        let category = item.pointOfInterestCategory.map(categoryName) ?? ""
        let placemark = item.placemark
        let street = [placemark.subThoroughfare, placemark.thoroughfare].compactMap { $0 }.joined(separator: " ")
        let address = [street, placemark.locality ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
        return PlaceOption(name: name, subtitle: category.isEmpty ? (placemark.locality ?? "") : category, address: address)
    }

    private static func categoryName(_ category: MKPointOfInterestCategory) -> String {
        // "MKPOICategoryRestaurant" -> "Restaurant"
        let raw = category.rawValue.replacingOccurrences(of: "MKPOICategory", with: "")
        var words = ""
        for ch in raw {
            if ch.isUppercase && !words.isEmpty { words.append(" ") }
            words.append(ch)
        }
        return words
    }
}
