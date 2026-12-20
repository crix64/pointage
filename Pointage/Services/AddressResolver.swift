// Pointage/Services/AddressResolver.swift
// Conversion coordonnées → adresse lisible (rue, code postal, ville).

import Foundation
import CoreLocation

@MainActor
enum AddressResolver {
    private static let geocoder = CLGeocoder()

    static func address(latitude: Double, longitude: Double) async -> String? {
        let location = CLLocation(latitude: latitude, longitude: longitude)
        guard let placemarks = try? await geocoder.reverseGeocodeLocation(location, preferredLocale: Fmt.fr),
              let pm = placemarks.first else { return nil }

        let street = [pm.subThoroughfare, pm.thoroughfare].compactMap { $0 }.joined(separator: " ")
        let city = [pm.postalCode, pm.locality].compactMap { $0 }.joined(separator: " ")
        let firstPart = street.isEmpty ? (pm.name ?? "") : street
        let parts = [firstPart, city].filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}
