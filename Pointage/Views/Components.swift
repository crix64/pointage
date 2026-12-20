// Pointage/Views/Components.swift
// Éléments réutilisés : ligne d'un point GPS et carte de la journée.

import SwiftUI
import MapKit

extension LocationPoint {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct PointRow: View {
    let point: LocationPoint

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(Fmt.time.string(from: point.date))
                    .font(.headline.monospacedDigit())
                Spacer()
                Text("± \(Int(point.accuracy)) m")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(point.address ?? "Adresse en cours de recherche…")
                .font(.subheadline)
            Text(String(format: "%.5f, %.5f", point.latitude, point.longitude))
                .font(.caption2.monospaced())
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

struct JournalMapView: View {
    let points: [LocationPoint]

    var body: some View {
        Map(initialPosition: .automatic) {
            if points.count > 1 {
                MapPolyline(coordinates: points.map(\.coordinate))
                    .stroke(.blue, lineWidth: 3)
            }
            ForEach(points) { point in
                Annotation(Fmt.time.string(from: point.date), coordinate: point.coordinate) {
                    Circle()
                        .fill(color(for: point))
                        .frame(width: 12, height: 12)
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                }
            }
        }
        .id(points.count)
    }

    private func color(for point: LocationPoint) -> Color {
        if point.index == 0 { return .green }
        if point.index == points.count - 1 { return .red }
        return .blue
    }
}
