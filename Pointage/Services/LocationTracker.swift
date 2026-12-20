// Pointage/Services/LocationTracker.swift
// Cœur de l'app : démarrage / pause / fin de journée, relevé GPS toutes les 15 min pile,
// démarrage automatique au départ du domicile ou du dépôt, clôture et envoi du journal.

import Foundation
import CoreLocation
import UIKit
import WidgetKit

@MainActor
final class LocationTracker: NSObject, ObservableObject {
    static let shared = LocationTracker()

    enum Trigger {
        case manual, notification, shortcut, region(String)

        var note: String {
            switch self {
            case .manual: return "manuel"
            case .shortcut: return "depuis le widget ou Siri"
            case .notification: return "depuis le rappel"
            case .region(let id): return id == "domicile" ? "départ du domicile détecté" : "départ du dépôt détecté"
            }
        }
    }

    @Published private(set) var authorization: CLAuthorizationStatus = .notDetermined
    @Published private(set) var today: JournalDay?
    @Published private(set) var nextPointDate: Date?
    @Published private(set) var isSampling = false
    @Published private(set) var isFinalizing = false
    @Published var message: String?

    private let manager = CLLocationManager()
    private var backgroundSession: CLBackgroundActivitySession?
    private var timer: Timer?
    private var tracking = false
    private var bootstrapped = false
    private var closingStale = false

    // Relevé précis autour de chaque quart d'heure
    private var samplingDeadline: Date?
    private var bestSample: CLLocation?
    private var lastLocation: CLLocation?
    private static let goodAccuracy: CLLocationAccuracy = 20       // mètres
    private static let samplingWindow: TimeInterval = 25           // secondes

    // Capture ponctuelle (enregistrer domicile / dépôt)
    private var captureHandlers: [(CLLocation?) -> Void] = []

    private var store: JournalStore { JournalStore.shared }

    private override init() {
        super.init()
        manager.delegate = self
        manager.pausesLocationUpdatesAutomatically = false
        manager.showsBackgroundLocationIndicator = true
        manager.activityType = .other
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.distanceFilter = kCLDistanceFilterNone
        authorization = manager.authorizationStatus
    }

    // MARK: - Lancement

    /// Appelé au lancement (y compris quand iOS relance l'app en arrière-plan pour un événement de position).
    func bootstrap() {
        guard !bootstrapped else { return }
        bootstrapped = true
        reloadToday()
        if let day = today, day.isRunning, !day.isPaused {
            startTracking()
        }
        configureRegions()
        NotificationService.shared.refresh()
        BackgroundRefresh.schedule()
        Task {
            await closeStaleDays()
            await MailService.shared.flush()
        }
    }

    func reloadToday() {
        let key = DayKey.string(for: Date())
        if !isFinalizing {
            today = store.load(key)
        }
        publishWidget()
    }

    // MARK: - Autorisations

    func requestPermission() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            manager.requestAlwaysAuthorization()
        default:
            openSettings()
        }
    }

    func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - Journée

    func startDay(trigger: Trigger) {
        let now = Date()
        let key = DayKey.string(for: now)
        var day = store.load(key) ?? JournalDay(dayKey: key, ownerName: AppSettings.shared.ownerName)

        if day.isClosed {
            message = "La journée d'aujourd'hui est déjà clôturée."
            return
        }
        if day.isRunning {
            if day.isPaused { resume() } else { startTracking() }
            return
        }

        message = nil
        day.ownerName = AppSettings.shared.ownerName
        day.addEvent(.debut, at: now, note: trigger.note)
        persist(day)
        NotificationService.shared.cancelReminder(dayKey: key)
        startTracking()
        beginSampling()

        if case .region = trigger {
            NotificationService.shared.notifyNow(title: "Journée démarrée",
                                                 body: "\(trigger.note.capitalizedFirst) : enregistrement de ta position en cours.")
        }
    }

    func pause() {
        guard var day = today, day.isRunning, !day.isPaused else { return }
        day.addEvent(.pause, at: Date())
        persist(day)
        stopTracking()
    }

    func resume() {
        guard var day = today, day.isRunning, day.isPaused else { return }
        day.addEvent(.reprise, at: Date())
        persist(day)
        startTracking()
        beginSampling()
    }

    func endDay(auto: Bool) {
        guard var day = today, day.isRunning, !isFinalizing else { return }
        isFinalizing = true

        // Dernier point si une position récente est disponible.
        if !day.isPaused, let loc = lastLocation, Date().timeIntervalSince(loc.timestamp) < 120 {
            day.appendPoint(date: loc.timestamp, latitude: loc.coordinate.latitude,
                            longitude: loc.coordinate.longitude, accuracy: loc.horizontalAccuracy)
        }
        stopTracking()

        // Temps supplémentaire pour finir (PDF + mail) même si l'app passe en arrière-plan.
        let background = BackgroundTaskBox()
        background.begin(name: "cloture")
        let snapshot = day
        Task {
            await finalize(snapshot, auto: auto, at: Date())
            isFinalizing = false
            background.end()
        }
    }

    /// Clôt un journal : événement de fin, adresses manquantes, JSON figé, PDF, mail.
    private func finalize(_ input: JournalDay, auto: Bool, at endDate: Date) async {
        var day = input
        day.addEvent(auto ? .finAuto : .fin, at: endDate)

        for i in day.points.indices where day.points[i].address == nil {
            day.points[i].address = await AddressResolver.address(latitude: day.points[i].latitude,
                                                                  longitude: day.points[i].longitude)
        }
        day.isClosed = true
        day.closedAt = Date()

        do {
            try store.save(day)
            try await buildPDF(for: day)
            if day.dayKey == DayKey.string(for: Date()) { today = day }
            publishWidget()

            MailService.shared.enqueue(day.dayKey)
            await MailService.shared.flush()
            if MailService.shared.sent[day.dayKey] != nil {
                NotificationService.shared.notifyNow(title: "Journal envoyé",
                                                     body: "Le journal du \(Fmt.longDate(dayKey: day.dayKey)) a été envoyé par mail.")
            } else {
                NotificationService.shared.notifyNow(title: "Journal clôturé",
                                                     body: "Envoi par mail en attente : il sera réessayé automatiquement.")
            }
        } catch {
            message = "Erreur à la clôture : \(error.localizedDescription)"
        }
    }

    private func buildPDF(for day: JournalDay) async throws {
        let jsonHash = store.jsonSHA256(day.dayKey) ?? "—"
        let pdf = await PDFGenerator.make(day: day, jsonHash: jsonHash)
        try store.savePDF(pdf, dayKey: day.dayKey)
    }

    /// Clôture les journées des jours précédents restées ouvertes, et refait les PDF manquants.
    func closeStaleDays() async {
        guard !closingStale else { return }
        closingStale = true
        defer { closingStale = false }
        let todayKey = DayKey.string(for: Date())
        for key in store.allDayKeys() where key < todayKey {
            guard let day = store.load(key) else { continue }
            if !day.isClosed {
                let end = [day.points.last?.date, day.events.last?.date].compactMap { $0 }.max() ?? Date()
                await finalize(day, auto: true, at: end)
            } else if !store.pdfExists(key) {
                try? await buildPDF(for: day)
            }
        }
    }

    // MARK: - Suivi GPS

    private func startTracking() {
        guard !tracking else { return }
        tracking = true
        if backgroundSession == nil {
            backgroundSession = CLBackgroundActivitySession()
        }
        manager.allowsBackgroundLocationUpdates = true
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.startUpdatingLocation()
        // Filet de sécurité : relance l'app si iOS l'a fermée.
        manager.startMonitoringSignificantLocationChanges()
        if nextPointDate == nil { nextPointDate = Quarter.next(after: Date()) }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.evaluate() }
        }
        publishWidget()
    }

    private func stopTracking() {
        tracking = false
        manager.stopUpdatingLocation()
        manager.stopMonitoringSignificantLocationChanges()
        backgroundSession?.invalidate()
        backgroundSession = nil
        timer?.invalidate()
        timer = nil
        samplingDeadline = nil
        bestSample = nil
        isSampling = false
        nextPointDate = nil
        publishWidget()
    }

    private func beginSampling() {
        guard samplingDeadline == nil else { return }
        samplingDeadline = Date().addingTimeInterval(Self.samplingWindow)
        bestSample = nil
        isSampling = true
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    private func handle(_ locations: [CLLocation]) {
        let now = Date()
        for loc in locations where loc.horizontalAccuracy >= 0 {
            lastLocation = loc
            if samplingDeadline != nil, now.timeIntervalSince(loc.timestamp) < 30 {
                if let best = bestSample {
                    if loc.horizontalAccuracy < best.horizontalAccuracy { bestSample = loc }
                } else {
                    bestSample = loc
                }
            }
        }
        if let loc = lastLocation, !captureHandlers.isEmpty, loc.horizontalAccuracy <= 100 {
            flushCapture(loc)
        }
        evaluate()
    }

    private func evaluate() {
        guard tracking, let day = today, day.isRunning, !day.isPaused else { return }
        let now = Date()

        // Passage de minuit : on clôt la journée.
        if DayKey.string(for: now) != day.dayKey {
            endDay(auto: true)
            return
        }

        // Arrêt automatique à l'heure de fin prévue (seulement si la journée a commencé avant).
        let plan = PlanningStore.shared.today
        if AppSettings.shared.autoStop, plan.plan.works, now >= plan.end,
           let start = day.startDate, start < plan.end {
            endDay(auto: true)
            return
        }

        if let deadline = samplingDeadline {
            if let best = bestSample, best.horizontalAccuracy <= Self.goodAccuracy || now >= deadline {
                commit(best)
            } else if now >= deadline {
                if let last = lastLocation, now.timeIntervalSince(last.timestamp) < 300 {
                    commit(last)
                } else {
                    // Aucun signal : on réessaie au prochain quart d'heure.
                    finishSampling()
                }
            }
            return
        }

        if let due = nextPointDate, now >= due {
            beginSampling()
        }
    }

    private func finishSampling() {
        samplingDeadline = nil
        bestSample = nil
        isSampling = false
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        nextPointDate = Quarter.next(after: Date())
        publishWidget()
    }

    private func commit(_ loc: CLLocation) {
        finishSampling()
        guard var day = today, day.isRunning else { return }
        let point = day.appendPoint(date: loc.timestamp, latitude: loc.coordinate.latitude,
                                    longitude: loc.coordinate.longitude, accuracy: loc.horizontalAccuracy)
        persist(day)
        let key = day.dayKey
        Task {
            if let address = await AddressResolver.address(latitude: point.latitude, longitude: point.longitude) {
                updateAddress(address, index: point.index, dayKey: key)
            }
        }
    }

    private func updateAddress(_ address: String, index: Int, dayKey: String) {
        guard var day = today, day.dayKey == dayKey, !day.isClosed, day.points.indices.contains(index) else { return }
        day.points[index].address = address
        persist(day)
    }

    private func persist(_ day: JournalDay) {
        do {
            try store.save(day)
            today = day
        } catch {
            message = error.localizedDescription
        }
        publishWidget()
    }

    // MARK: - Domicile / dépôt

    /// Renvoie la position actuelle (pour enregistrer le domicile ou le dépôt).
    func captureLocation(_ handler: @escaping (CLLocation?) -> Void) {
        if let loc = lastLocation, Date().timeIntervalSince(loc.timestamp) < 60, loc.horizontalAccuracy <= 100 {
            handler(loc)
            return
        }
        captureHandlers.append(handler)
        if !tracking {
            manager.desiredAccuracy = kCLLocationAccuracyBest
            manager.requestLocation()
        }
        Task {
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            self.flushCapture(self.lastLocation)
        }
    }

    private func flushCapture(_ loc: CLLocation?) {
        guard !captureHandlers.isEmpty else { return }
        let handlers = captureHandlers
        captureHandlers = []
        if !tracking { manager.desiredAccuracy = kCLLocationAccuracyHundredMeters }
        handlers.forEach { $0(loc) }
    }

    func configureRegions() {
        for region in manager.monitoredRegions {
            manager.stopMonitoring(for: region)
        }
        let settings = AppSettings.shared
        guard settings.autoStart,
              CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else { return }
        let radius = min(settings.regionRadius, manager.maximumRegionMonitoringDistance)
        let places: [(String, SavedPlace?)] = [("domicile", settings.home), ("depot", settings.depot)]
        for (id, place) in places {
            guard let place else { continue }
            let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: place.latitude,
                                                                         longitude: place.longitude),
                                          radius: radius, identifier: id)
            region.notifyOnEntry = false
            region.notifyOnExit = true
            manager.startMonitoring(for: region)
        }
    }

    private func handleExit(_ region: CLRegion) {
        guard AppSettings.shared.autoStart else { return }
        let now = Date()
        let plan = PlanningStore.shared.today
        guard plan.plan.works,
              now >= plan.start.addingTimeInterval(-2 * 3600),
              now < plan.end else { return }
        reloadToday()
        if let day = today, day.hasStarted { return }
        startDay(trigger: .region(region.identifier))
    }

    // MARK: - Widget

    private func publishWidget() {
        let key = DayKey.string(for: Date())
        var state = SharedState.empty
        state.dayKey = key
        if let day = today, day.dayKey == key {
            if day.isClosed {
                state.status = .cloture
            } else if day.isPaused {
                state.status = .pause
            } else if day.isRunning {
                state.status = .enCours
            }
            state.pointCount = day.points.count
            state.lastPointDate = day.points.last?.date
            state.lastAddress = day.points.last?.address
        }
        state.nextPointDate = nextPointDate
        if state != SharedState.load() {
            state.save()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}

// MARK: - Tâche d'arrière-plan (temps supplémentaire accordé par iOS)

@MainActor
final class BackgroundTaskBox {
    private var id: UIBackgroundTaskIdentifier = .invalid

    func begin(name: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

// MARK: - CLLocationManagerDelegate
// Le gestionnaire est créé sur le fil principal : ses rappels y arrivent aussi.

extension LocationTracker: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated { self.handle(locations) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated {
            self.authorization = status
            if status == .authorizedAlways { self.configureRegions() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        MainActor.assumeIsolated { self.handleExit(region) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // « Position inconnue » est passager : iOS continue de chercher.
        if (error as? CLError)?.code == .locationUnknown { return }
        MainActor.assumeIsolated { self.flushCapture(nil) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?,
                                     withError error: Error) {}
}
