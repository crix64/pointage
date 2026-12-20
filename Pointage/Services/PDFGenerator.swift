// Pointage/Services/PDFGenerator.swift
// Génère le PDF lisible du journal : résumé, carte, tableau des points, empreintes d'intégrité.

import UIKit
import MapKit

// Seuls `make` et la carte tournent sur le fil principal ; le dessin du PDF n'en dépend pas
// (le rendu UIGraphicsPDFRenderer appelle son bloc hors acteur avec le SDK iOS 26).
enum PDFGenerator {
    private static let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // A4
    private static let margin: CGFloat = 40
    private static var contentWidth: CGFloat { pageRect.width - 2 * margin }
    private static let footerHeight: CGFloat = 40

    @MainActor
    static func make(day: JournalDay, jsonHash: String) async -> Data {
        let map = await mapImage(for: day)
        return render(day: day, jsonHash: jsonHash, mapImage: map)
    }

    // MARK: - Carte

    private final class Once {
        var done = false
    }

    @MainActor
    private static func mapImage(for day: JournalDay) async -> UIImage? {
        let coords = day.points.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
        guard !coords.isEmpty else { return nil }

        let options = MKMapSnapshotter.Options()
        options.region = region(for: coords)
        options.size = CGSize(width: contentWidth, height: 240)
        options.scale = 2
        let snapshotter = MKMapSnapshotter(options: options)
        let once = Once()

        return await withCheckedContinuation { continuation in
            snapshotter.start { snapshot, _ in
                guard !once.done else { return }
                once.done = true
                continuation.resume(returning: snapshot.map { draw($0, coords: coords) })
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
                guard !once.done else { return }
                once.done = true
                snapshotter.cancel()
                continuation.resume(returning: nil)
            }
        }
    }

    private static func region(for coords: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        let lats = coords.map(\.latitude)
        let lons = coords.map(\.longitude)
        let minLat = lats.min() ?? 0, maxLat = lats.max() ?? 0
        let minLon = lons.min() ?? 0, maxLon = lons.max() ?? 0
        let center = CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2)
        let span = MKCoordinateSpan(latitudeDelta: max((maxLat - minLat) * 1.4, 0.01),
                                    longitudeDelta: max((maxLon - minLon) * 1.4, 0.01))
        return MKCoordinateRegion(center: center, span: span)
    }

    private static func draw(_ snapshot: MKMapSnapshotter.Snapshot, coords: [CLLocationCoordinate2D]) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = snapshot.image.scale
        let renderer = UIGraphicsImageRenderer(size: snapshot.image.size, format: format)
        return renderer.image { _ in
            snapshot.image.draw(at: .zero)
            let points = coords.map { snapshot.point(for: $0) }

            let path = UIBezierPath()
            for (i, p) in points.enumerated() {
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            UIColor.systemBlue.withAlphaComponent(0.7).setStroke()
            path.lineWidth = 2.5
            path.stroke()

            for (i, p) in points.enumerated() {
                let r: CGFloat = 5
                let rect = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
                let color: UIColor = i == 0 ? .systemGreen : (i == points.count - 1 ? .systemRed : .systemBlue)
                color.setFill()
                let dot = UIBezierPath(ovalIn: rect)
                dot.fill()
                UIColor.white.setStroke()
                dot.lineWidth = 1.5
                dot.stroke()
            }
        }
    }

    // MARK: - Rendu

    private enum Row {
        case point(LocationPoint)
        case event(JournalEvent)

        var date: Date {
            switch self {
            case .point(let p): return p.date
            case .event(let e): return e.date
            }
        }
    }

    private static func render(day: JournalDay, jsonHash: String, mapImage: UIImage?) -> Data {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: "Journal de présence \(day.dayKey)",
            kCGPDFContextCreator as String: "Pointage",
            kCGPDFContextAuthor as String: day.ownerName
        ]
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)

        return renderer.pdfData { ctx in
            var page = 0
            var y: CGFloat = margin
            let bottom = pageRect.height - margin - footerHeight

            func newPage() {
                ctx.beginPage()
                page += 1
                y = margin
                drawFooter(day: day, page: page)
            }

            func ensureSpace(_ height: CGFloat) {
                if y + height > bottom { newPage() }
            }

            newPage()

            // En-tête
            y += text("Journal de présence", at: CGPoint(x: margin, y: y), width: contentWidth,
                      font: .boldSystemFont(ofSize: 22))
            y += 4
            y += text(Fmt.longDate(dayKey: day.dayKey), at: CGPoint(x: margin, y: y), width: contentWidth,
                      font: .systemFont(ofSize: 15), color: .darkGray)
            if !day.ownerName.isEmpty {
                y += 2
                y += text("Salarié : \(day.ownerName)", at: CGPoint(x: margin, y: y), width: contentWidth,
                          font: .systemFont(ofSize: 13))
            }
            y += 14

            // Résumé
            var summary: [String] = []
            if let start = day.startDate { summary.append("Début : \(Fmt.time.string(from: start))") }
            if let end = day.endDate { summary.append("Fin : \(Fmt.time.string(from: end))") }
            if let start = day.startDate, let end = day.endDate {
                let pauses = day.pauseDuration(now: end)
                summary.append("Pauses : \(Fmt.duration(pauses))")
                summary.append("Temps de présence : \(Fmt.duration(end.timeIntervalSince(start) - pauses))")
            }
            summary.append("Points GPS : \(day.points.count) (relevé toutes les 15 minutes)")
            y += text(summary.joined(separator: "   •   "), at: CGPoint(x: margin, y: y), width: contentWidth,
                      font: .systemFont(ofSize: 11))
            y += 14

            // Carte
            if let mapImage {
                let height = contentWidth * mapImage.size.height / max(mapImage.size.width, 1)
                ensureSpace(height + 10)
                mapImage.draw(in: CGRect(x: margin, y: y, width: contentWidth, height: height))
                UIColor.lightGray.setStroke()
                UIBezierPath(rect: CGRect(x: margin, y: y, width: contentWidth, height: height)).stroke()
                y += height + 6
                y += text("Vert : premier point  •  Rouge : dernier point", at: CGPoint(x: margin, y: y),
                          width: contentWidth, font: .systemFont(ofSize: 8), color: .gray)
                y += 12
            }

            // Tableau
            let columns: [(String, CGFloat)] = [("Heure", 50), ("Adresse", 235), ("Coordonnées GPS", 150), ("Précision", 80)]

            func drawHeader() {
                ensureSpace(24)
                UIColor(white: 0.92, alpha: 1).setFill()
                UIBezierPath(rect: CGRect(x: margin, y: y, width: contentWidth, height: 18)).fill()
                var x = margin + 4
                for (title, width) in columns {
                    text(title, at: CGPoint(x: x, y: y + 3), width: width - 8, font: .boldSystemFont(ofSize: 9))
                    x += width
                }
                y += 20
            }

            drawHeader()

            let rows: [Row] = (day.points.map { Row.point($0) } + day.events.map { Row.event($0) })
                .sorted { $0.date < $1.date }

            for row in rows {
                switch row {
                case .event(let event):
                    let h = textHeight(event.label, width: contentWidth - 58, font: .italicSystemFont(ofSize: 9))
                    if y + h + 6 > bottom { newPage(); drawHeader() }
                    text(Fmt.time.string(from: event.date), at: CGPoint(x: margin + 4, y: y),
                         width: 42, font: .italicSystemFont(ofSize: 9), color: .systemIndigo)
                    text(event.label, at: CGPoint(x: margin + 54, y: y), width: contentWidth - 58,
                         font: .italicSystemFont(ofSize: 9), color: .systemIndigo)
                    y += h + 6

                case .point(let point):
                    let address = point.address ?? "Adresse non trouvée"
                    let h = max(textHeight(address, width: columns[1].1 - 8, font: .systemFont(ofSize: 9)), 12)
                    if y + h + 6 > bottom { newPage(); drawHeader() }
                    var x = margin + 4
                    let values = [
                        Fmt.timeSeconds.string(from: point.date),
                        address,
                        String(format: "%.6f, %.6f", point.latitude, point.longitude),
                        String(format: "± %.0f m", point.accuracy)
                    ]
                    for (i, value) in values.enumerated() {
                        text(value, at: CGPoint(x: x, y: y), width: columns[i].1 - 8, font: .systemFont(ofSize: 9))
                        x += columns[i].1
                    }
                    y += h + 4
                    UIColor(white: 0.88, alpha: 1).setStroke()
                    let line = UIBezierPath()
                    line.move(to: CGPoint(x: margin, y: y))
                    line.addLine(to: CGPoint(x: margin + contentWidth, y: y))
                    line.lineWidth = 0.5
                    line.stroke()
                    y += 2
                }
            }

            // Intégrité
            let integrity = """
            Chaque point GPS est relié au précédent par une empreinte SHA-256 (chaîne de hachage). \
            Modifier, supprimer ou insérer un point rend la chaîne invalide. \
            Le fichier de preuve JSON joint au mail permet de le vérifier (outil verifier_journal.py du projet).

            Chaîne : \(day.verifyChain() ? "intègre" : "ROMPUE")
            Premier maillon : \(day.genesisHash)
            Dernier maillon : \(day.lastHash)
            SHA-256 du fichier JSON : \(jsonHash)
            Clôturé le : \(day.closedAt.map { Fmt.dateTime($0) } ?? "—")
            """
            let h = textHeight(integrity, width: contentWidth, font: .monospacedSystemFont(ofSize: 8, weight: .regular))
            ensureSpace(h + 40)
            y += 16
            y += text("Intégrité du journal", at: CGPoint(x: margin, y: y), width: contentWidth,
                      font: .boldSystemFont(ofSize: 12))
            y += 6
            text(integrity, at: CGPoint(x: margin, y: y), width: contentWidth,
                 font: .monospacedSystemFont(ofSize: 8, weight: .regular), color: .darkGray)
        }
    }

    private static func drawFooter(day: JournalDay, page: Int) {
        let footer = "Pointage — journal du \(day.dayKey) — empreinte \(day.lastHash.prefix(16))… — page \(page)"
        text(footer, at: CGPoint(x: margin, y: pageRect.height - margin - 10), width: contentWidth,
             font: .systemFont(ofSize: 7), color: .gray)
    }

    // MARK: - Texte

    private static func attributes(font: UIFont, color: UIColor) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        return [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
    }

    private static func textHeight(_ string: String, width: CGFloat, font: UIFont) -> CGFloat {
        let rect = (string as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                     options: [.usesLineFragmentOrigin, .usesFontLeading],
                                                     attributes: attributes(font: font, color: .black),
                                                     context: nil)
        return ceil(rect.height)
    }

    @discardableResult
    private static func text(_ string: String, at point: CGPoint, width: CGFloat,
                             font: UIFont, color: UIColor = .black) -> CGFloat {
        let height = textHeight(string, width: width, font: font)
        (string as NSString).draw(with: CGRect(x: point.x, y: point.y, width: width, height: height),
                                  options: [.usesLineFragmentOrigin, .usesFontLeading],
                                  attributes: attributes(font: font, color: color),
                                  context: nil)
        return height
    }
}
