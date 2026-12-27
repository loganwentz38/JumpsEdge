//
//  AthleteStore.swift
//  JumpersEdge
//
//  Created by Logan Wentz on 3/7/26.
//

import Foundation
import CoreData
import os

/// Messages are shown to the coach as they are.
nonisolated enum AthleteStoreError: LocalizedError, Equatable {
    case athleteNotFound
    case notSaved
    case videoNotDeleted
    case videosNotChecked
    case videoNotUnlinked

    var errorDescription: String? {
        switch self {
        case .athleteNotFound:
            return "This athlete no longer exists. They may have been deleted in another window."
        case .notSaved:
            return "The change couldn't be saved. Check that the iPad has free storage, then try again."
        case .videoNotDeleted:
            return "The video file couldn't be deleted. Try again, or restart the iPad if it keeps happening."
        case .videosNotChecked:
            return "The videos on this iPad couldn't be checked. Try again, or restart the iPad if it keeps happening."
        case .videoNotUnlinked:
            return "This video is no longer unlinked. It may have been assigned or deleted in another window."
        }
    }
}

/// Saves athletes, their analyses and links to their recordings.
///
/// Main actor only (the app target's default), because it uses Core Data's view
/// context. Every change either saves or is undone and throws.
///
/// Life of a video file:
/// 1. The camera writes it to VideoStorage.directory, and `addVideo` links it to
///    the athlete as soon as the recording finishes, before any analysis.
/// 2. `addJumpAnalysis` records its measurements. Without them the athlete's page
///    lists it as not analyzed.
/// 3. Deleting the video, its analysis or its athlete deletes the file, always
///    after the save, so a failed save never loses a recording.
/// A file that ends up with no link stays on disk until the coach assigns or
/// deletes it on the Unlinked Videos screen. Nothing deletes it automatically.
class AthleteStore {
    static let shared = AthleteStore()

    /// Posted after every saved change, so other open windows can refresh.
    static let didChange = Notification.Name("AthleteStoreDidChange")

    private static let hasSeededKey = "hasSeededSampleAthletes"

    private let stack: CoreDataStack
    private let defaults: UserDefaults
    private let videoDirectory: URL
    private let removeFile: (URL) throws -> Void
    /// Names of files being recorded or finalized, in any window.
    private var activeRecordings: Set<String> = []
    private var context: NSManagedObjectContext { stack.context }

    /// The parameters exist so tests can avoid the app's own data.
    init(stack: CoreDataStack = .shared,
         defaults: UserDefaults = .standard,
         videoDirectory: URL = VideoStorage.directory,
         removeFile: @escaping (URL) throws -> Void = { try FileManager.default.removeItem(at: $0) }) {
        self.stack = stack
        self.defaults = defaults
        self.videoDirectory = videoDirectory
        self.removeFile = removeFile
        seedIfNeeded()
    }

    var athletes: [Athlete] {
        let request: NSFetchRequest<AthleteEntity> = AthleteEntity.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: true)]

        do {
            let entities = try context.fetch(request)

            // Give athletes created before V3 an id, saving once for all of them
            // rather than once each. This saves the context directly because a
            // rollback would remove the ids and hide those athletes.
            var needsSave = false
            for entity in entities where entity.id == nil {
                entity.id = UUID()
                needsSave = true
            }
            if needsSave {
                do {
                    try context.save()
                } catch {
                    Logger.store.error("Failed to save new athlete ids: \(error.localizedDescription)")
                }
            }

            return entities.compactMap { entity in
                guard let id = entity.id else { return nil }

                let event = JumpEvent(rawValue: entity.event ?? "Long Jump") ?? .longJump
                let videoPaths = entity.videoURLsData ?? []
                let videoURLs = videoPaths.compactMap { VideoStorage.url(forStored: $0) }

                let analysisEntities = entity.jumpAnalyses?.allObjects as? [JumpAnalysisEntity] ?? []
                let analyses = analysisEntities
                    .sorted { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
                    .map { ae in
                        JumpAnalysis(
                            id: ae.id ?? UUID(),
                            approachSpeed: ae.approachSpeed,
                            topSpeed: ae.topSpeed,
                            strideLength: ae.strideLength,
                            strideVariation: ae.strideVariation >= 0 ? ae.strideVariation : nil,
                            date: ae.date ?? Date(),
                            videoURL: VideoStorage.url(forStored: ae.videoPath ?? "")
                                ?? URL(fileURLWithPath: "/missing")
                        )
                    }

                return Athlete(
                    id: id,
                    firstName: entity.firstName ?? "",
                    lastName: entity.lastName ?? "",
                    event: event,
                    height: entity.height,
                    jumpAnalyses: analyses,
                    videoURLs: videoURLs
                )
            }
        } catch {
            Logger.store.error("Failed to fetch athletes: \(error.localizedDescription)")
            return []
        }
    }

    // MARK: - CRUD

    func add(_ athlete: Athlete) throws {
        insert(athlete)
        try save()
    }

    /// Saves the name, event and height. Videos and analyses are left alone,
    /// because `athlete` may be an old copy from another window.
    func update(_ athlete: Athlete) throws {
        let entity = try existingEntity(for: athlete.id)
        entity.firstName = athlete.firstName
        entity.lastName = athlete.lastName
        entity.event = athlete.event.rawValue
        entity.height = athlete.height
        try save()
    }

    /// Deletes the athlete with their analyses and recordings. Throws if the
    /// athlete couldn't be deleted. Returns how many video files couldn't be
    /// removed afterwards, when the athlete is already gone.
    func delete(id athleteID: UUID) throws -> Int {
        let entity = try existingEntity(for: athleteID)
        let analyses = entity.jumpAnalyses?.allObjects as? [JumpAnalysisEntity] ?? []
        let stored = (entity.videoURLsData ?? []) + analyses.compactMap(\.videoPath)
        let files = Set(stored.compactMap { VideoStorage.url(forStored: $0) })

        context.delete(entity)
        try save()
        let failures = files.filter { !removeVideoFile($0) }.count
        postChange()    // again, now that the files are gone and can't look unlinked
        return failures
    }

    // MARK: - Video

    /// Links a recording to an athlete. Does nothing if it's already linked.
    func addVideo(_ url: URL, toAthleteID athleteID: UUID) throws {
        link(url, to: try existingEntity(for: athleteID))
        try save()
    }

    /// Deletes a recording and, if it was analyzed, its measurements. If the file
    /// can't be removed the recording is linked again, so it can be retried.
    /// The file is deleted even if the athlete is gone.
    func deleteVideo(_ url: URL, fromAthleteID athleteID: UUID) throws {
        if let entity = try entity(for: athleteID) {
            let name = VideoStorage.storedName(for: url)
            unlink(name, from: entity)
            let analyses = entity.jumpAnalyses?.allObjects as? [JumpAnalysisEntity] ?? []
            for analysis in analyses where storedName(of: analysis) == name {
                context.delete(analysis)
            }
            try save()
        }
        guard removeVideoFile(url) else {
            try? addVideo(url, toAthleteID: athleteID)
            throw AthleteStoreError.videoNotDeleted
        }
        postChange()    // again, now that the file is gone and can't look unlinked
    }

    // MARK: - Unlinked Videos

    /// Call before recording to `url`, so the unfinished file isn't listed as unlinked.
    func recordingWillStart(at url: URL) {
        activeRecordings.insert(VideoStorage.storedName(for: url))
    }

    /// Call once the file is finished and linking it was attempted, or it was discarded.
    func recordingDidEnd(at url: URL) {
        activeRecordings.remove(VideoStorage.storedName(for: url))
        postChange()
    }

    /// The app's recordings that no athlete or analysis refers to, newest first.
    /// Throws if anything can't be read, because a linked video could then look
    /// unlinked and be deleted.
    func unlinkedVideoURLs() throws -> [URL] {
        do {
            // Without an open store, fetches return nothing instead of failing.
            guard context.persistentStoreCoordinator?.persistentStores.isEmpty == false else {
                throw AthleteStoreError.videosNotChecked
            }
            let athletes = try context.fetch(AthleteEntity.fetchRequest() as NSFetchRequest<AthleteEntity>)
            let analyses = try context.fetch(JumpAnalysisEntity.fetchRequest() as NSFetchRequest<JumpAnalysisEntity>)
            // Older versions saved full paths, so compare names.
            let stored = athletes.flatMap { $0.videoURLsData ?? [] } + analyses.compactMap(\.videoPath)
            let known = activeRecordings.union(stored.map { ($0 as NSString).lastPathComponent })

            return try recordings()
                .filter { !known.contains($0.lastPathComponent) }
                .map { (url: $0, date: VideoStorage.recordingDate(of: $0) ?? .distantPast) }
                .sorted { $0.date > $1.date }
                .map(\.url)
        } catch {
            Logger.store.error("Failed to look for unlinked videos: \(error.localizedDescription)")
            throw AthleteStoreError.videosNotChecked
        }
    }

    /// Links an unlinked video, unless another window dealt with it first. Two
    /// athletes must never share a file, because deleting one would remove it.
    func assignUnlinkedVideo(_ url: URL, toAthleteID athleteID: UUID) throws {
        try requireUnlinked(url)
        try addVideo(url, toAthleteID: athleteID)
    }

    func deleteUnlinkedVideo(_ url: URL) throws {
        try requireUnlinked(url)
        guard removeVideoFile(url) else { throw AthleteStoreError.videoNotDeleted }
        postChange()
    }

    // MARK: - Jump Analysis

    /// Saves an analysis, and links its video in case that failed earlier.
    func addJumpAnalysis(_ analysis: JumpAnalysis, toAthleteID athleteID: UUID) throws {
        let athleteEntity = try existingEntity(for: athleteID)

        let analysisEntity = JumpAnalysisEntity(context: context)
        analysisEntity.id = analysis.id
        analysisEntity.approachSpeed = analysis.approachSpeed
        analysisEntity.strideLength = analysis.strideLength
        analysisEntity.strideVariation = analysis.strideVariation ?? -1
        analysisEntity.topSpeed = analysis.topSpeed
        analysisEntity.date = analysis.date
        analysisEntity.videoPath = VideoStorage.storedName(for: analysis.videoURL)
        analysisEntity.athlete = athleteEntity
        link(analysis.videoURL, to: athleteEntity)

        try save()
    }

    /// Deletes one jump's measurements and its recording. If the file can't be
    /// removed it stays linked, and is listed as a video without an analysis.
    func deleteJumpAnalysis(id analysisID: UUID) throws {
        let request: NSFetchRequest<JumpAnalysisEntity> = JumpAnalysisEntity.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", analysisID as CVarArg)
        guard let analysis = try fetch(request).first else { return }

        if let athleteID = analysis.athlete?.id, let name = storedName(of: analysis),
           let url = VideoStorage.url(forStored: name) {
            try deleteVideo(url, fromAthleteID: athleteID)
        } else {
            context.delete(analysis)
            try save()
        }
    }

    // MARK: - Private

    private func save() throws {
        do {
            try stack.saveContext()
        } catch {
            throw AthleteStoreError.notSaved    // CoreDataStack logged the details
        }
        postChange()
    }

    private func postChange() {
        NotificationCenter.default.post(name: Self.didChange, object: self)
    }

    private func requireUnlinked(_ url: URL) throws {
        let name = VideoStorage.storedName(for: url)
        guard try unlinkedVideoURLs().contains(where: { $0.lastPathComponent == name }) else {
            throw AthleteStoreError.videoNotUnlinked
        }
    }

    /// Video files named the way the camera names them. No folder means none.
    private func recordings() throws -> [URL] {
        do {
            return try FileManager.default
                .contentsOfDirectory(at: videoDirectory, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.hasPrefix("jump_") && $0.pathExtension == "mov" }
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
    }

    private func fetch<Entity: NSManagedObject>(_ request: NSFetchRequest<Entity>) throws -> [Entity] {
        do {
            return try context.fetch(request)
        } catch {
            Logger.store.error("Fetch failed: \(error.localizedDescription)")
            throw AthleteStoreError.notSaved
        }
    }

    private func entity(for athleteID: UUID) throws -> AthleteEntity? {
        let request: NSFetchRequest<AthleteEntity> = AthleteEntity.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", athleteID as CVarArg)
        request.fetchLimit = 1
        return try fetch(request).first
    }

    private func existingEntity(for athleteID: UUID) throws -> AthleteEntity {
        guard let entity = try entity(for: athleteID) else { throw AthleteStoreError.athleteNotFound }
        return entity
    }

    private func insert(_ athlete: Athlete) {
        let entity = AthleteEntity(context: context)
        entity.id = athlete.id
        entity.firstName = athlete.firstName
        entity.lastName = athlete.lastName
        entity.event = athlete.event.rawValue
        entity.height = athlete.height
        entity.videoURLsData = athlete.videoURLs.map { VideoStorage.storedName(for: $0) }
        entity.createdAt = Date()
    }

    private func link(_ url: URL, to entity: AthleteEntity) {
        let name = VideoStorage.storedName(for: url)
        let paths = entity.videoURLsData ?? []
        // Older versions saved full paths, so compare names.
        guard !paths.contains(where: { ($0 as NSString).lastPathComponent == name }) else { return }
        entity.videoURLsData = paths + [name]
    }

    private func unlink(_ name: String, from entity: AthleteEntity) {
        entity.videoURLsData = (entity.videoURLsData ?? []).filter { ($0 as NSString).lastPathComponent != name }
    }

    private func storedName(of analysis: JumpAnalysisEntity) -> String? {
        VideoStorage.url(forStored: analysis.videoPath ?? "").map { VideoStorage.storedName(for: $0) }
    }

    /// True if the file is gone, including when it was already missing.
    private func removeVideoFile(_ url: URL) -> Bool {
        do {
            try removeFile(url)
            return true
        } catch CocoaError.fileNoSuchFile {
            return true
        } catch {
            Logger.store.error("Failed to delete a video: \(error.localizedDescription)")
            return false
        }
    }

    // MARK: - Seed Data

    /// Adds sample athletes the first time the app runs, and never again, so they
    /// don't return after the coach deletes everyone. An existing install that
    /// already has athletes counts as seeded.
    private func seedIfNeeded() {
        guard !defaults.bool(forKey: Self.hasSeededKey) else { return }
        let request: NSFetchRequest<AthleteEntity> = AthleteEntity.fetchRequest()
        // A failed count doesn't mean the store is empty; try again next launch.
        guard let count = try? context.count(for: request) else { return }
        guard count == 0 else {
            defaults.set(true, forKey: Self.hasSeededKey)
            return
        }

        let samples = [
            Athlete(firstName: "Logan", lastName: "", event: .longJump, height: 1.83),
            Athlete(firstName: "Mike", lastName: "", event: .tripleJump, height: 1.78),
            Athlete(firstName: "Chris", lastName: "", event: .both, height: 1.91),
            Athlete(firstName: "Sam", lastName: "", event: .longJump, height: 1.75),
        ]

        samples.forEach(insert)
        do {
            try save()
            defaults.set(true, forKey: Self.hasSeededKey)
        } catch {
            Logger.store.error("Failed to save the sample athletes: \(error.localizedDescription)")
        }
    }
}
