//
//  AthleteStoreTests.swift
//  JumpersEdgeTests
//
//  Every test uses its own temporary store and settings, never the app's.
//

import CoreData
import Foundation
import Testing
import UIKit
@testable import JumpersEdge

@MainActor
struct AthleteStoreTests {

    private final class FileLog {
        var removed: [String] = []
        var error: Error?
    }

    private let stack: CoreDataStack
    private let defaults: UserDefaults
    private let files = FileLog()

    init() throws {
        stack = CoreDataStack(storeURL: temporaryStoreURL())
        defaults = try #require(UserDefaults(suiteName: "AthleteStoreTests-\(UUID().uuidString)"))
    }

    /// A store that only records which files it would delete.
    private func makeStore(seeded: Bool = true) -> AthleteStore {
        if seeded { defaults.set(true, forKey: "hasSeededSampleAthletes") }
        return AthleteStore(stack: stack, defaults: defaults, removeFile: { [files] url in
            if let error = files.error { throw error }
            files.removed.append(url.lastPathComponent)
        })
    }

    private func video(_ name: String) -> URL {
        VideoStorage.directory.appendingPathComponent(name)
    }

    private func analysis(of name: String) -> JumpAnalysis {
        JumpAnalysis(approachSpeed: 8, topSpeed: 9, strideLength: 2.1, strideVariation: 0.03, videoURL: video(name))
    }

    private func addAthlete(to store: AthleteStore) throws -> UUID {
        let athlete = Athlete(firstName: "Ann", lastName: "Lee", event: .longJump, height: 1.7)
        try store.add(athlete)
        return athlete.id
    }

    /// An athlete with no creation date is invalid, so the next save fails.
    private func breakNextSave() {
        _ = AthleteEntity(context: stack.context)
    }

    // MARK: - Videos

    @Test func aVideoIsLinkedOnceHoweverOftenItIsAdded() throws {
        let store = makeStore()
        let id = try addAthlete(to: store)
        try store.addVideo(video("a.mov"), toAthleteID: id)
        #expect(store.athletes[0].unanalyzedVideoURLs == [video("a.mov")])

        try store.addVideo(video("a.mov"), toAthleteID: id)
        try store.addJumpAnalysis(analysis(of: "a.mov"), toAthleteID: id)
        #expect(store.athletes[0].videoURLs == [video("a.mov")])
        #expect(store.athletes[0].unanalyzedVideoURLs.isEmpty)
        #expect(store.athletes[0].jumpAnalyses.first?.strideVariation == 0.03)
    }

    @Test func missingAthletesAreReported() throws {
        let store = makeStore()
        #expect(throws: AthleteStoreError.athleteNotFound) {
            try store.addVideo(video("a.mov"), toAthleteID: UUID())
        }
        #expect(throws: AthleteStoreError.athleteNotFound) {
            try store.addJumpAnalysis(analysis(of: "a.mov"), toAthleteID: UUID())
        }
    }

    @Test func deletingAVideoUnlinksItAndRemovesTheFile() throws {
        let store = makeStore()
        let id = try addAthlete(to: store)
        try store.addVideo(video("a.mov"), toAthleteID: id)
        try store.deleteVideo(video("a.mov"), fromAthleteID: id)
        #expect(store.athletes[0].videoURLs.isEmpty)
        #expect(files.removed == ["a.mov"])
    }

    @Test func aVideoWhoseFileCannotBeRemovedStaysListed() throws {
        let store = makeStore()
        let id = try addAthlete(to: store)
        try store.addVideo(video("a.mov"), toAthleteID: id)
        files.error = CocoaError(.fileWriteNoPermission)
        #expect(throws: AthleteStoreError.videoNotDeleted) {
            try store.deleteVideo(video("a.mov"), fromAthleteID: id)
        }
        #expect(store.athletes[0].unanalyzedVideoURLs == [video("a.mov")])
    }

    @Test func deletingOneJumpRemovesItsVideoAndLeavesTheOthers() throws {
        let store = makeStore()
        let id = try addAthlete(to: store)
        let first = analysis(of: "a.mov")
        try store.addJumpAnalysis(first, toAthleteID: id)
        try store.addJumpAnalysis(analysis(of: "b.mov"), toAthleteID: id)
        try store.deleteJumpAnalysis(id: first.id)
        #expect(store.athletes[0].jumpAnalyses.map(\.videoURL) == [video("b.mov")])
        #expect(store.athletes[0].videoURLs == [video("b.mov")])
        #expect(files.removed == ["a.mov"])
    }

    // MARK: - Failed saves

    @Test func aFailedSaveIsReportedAndUndone() throws {
        let store = makeStore()
        let id = try addAthlete(to: store)
        breakNextSave()
        #expect(throws: AthleteStoreError.notSaved) {
            try store.update(Athlete(id: id, firstName: "Changed", lastName: "", event: .both, height: 2))
        }
        #expect(store.athletes.map(\.name) == ["Ann Lee"])

        // The failure doesn't block later changes.
        try store.addVideo(video("a.mov"), toAthleteID: id)
        #expect(store.athletes[0].videoURLs.count == 1)
    }

    @Test func aFailedDeleteKeepsTheAthleteAndTheVideos() throws {
        let store = makeStore()
        let id = try addAthlete(to: store)
        let jump = analysis(of: "a.mov")
        try store.addJumpAnalysis(jump, toAthleteID: id)

        breakNextSave()
        #expect(throws: AthleteStoreError.notSaved) { _ = try store.delete(id: id) }
        breakNextSave()
        #expect(throws: AthleteStoreError.notSaved) { try store.deleteJumpAnalysis(id: jump.id) }
        breakNextSave()
        #expect(throws: AthleteStoreError.notSaved) { try store.deleteVideo(video("a.mov"), fromAthleteID: id) }

        #expect(store.athletes[0].jumpAnalyses.count == 1)
        #expect(files.removed.isEmpty)
    }

    @Test func deletingAnAthleteCountsVideosLeftBehind() throws {
        let store = makeStore()
        for (error, expected) in [(CocoaError(.fileNoSuchFile), 0), (CocoaError(.fileWriteNoPermission), 2)] {
            let id = try addAthlete(to: store)
            try store.addVideo(video("a.mov"), toAthleteID: id)
            try store.addJumpAnalysis(analysis(of: "b.mov"), toAthleteID: id)
            files.error = error
            #expect(try store.delete(id: id) == expected)
            #expect(store.athletes.isEmpty)
        }
    }

    // MARK: - Two windows

    @Test func savingAnOldCopyKeepsVideosAddedSince() throws {
        let store = makeStore()
        let id = try addAthlete(to: store)
        let oldCopy = store.athletes[0]
        try store.addVideo(video("a.mov"), toAthleteID: id)
        try store.update(oldCopy)
        #expect(store.athletes[0].videoURLs == [video("a.mov")])
    }

    // MARK: - Sample athletes

    @Test func samplesDoNotReturnAfterEveryoneIsDeleted() throws {
        let store = makeStore(seeded: false)
        #expect(store.athletes.count == 4)
        for athlete in store.athletes { _ = try store.delete(id: athlete.id) }
        #expect(makeStore(seeded: false).athletes.isEmpty)
    }

    @Test func anExistingInstallWithAthletesCountsAsSeeded() throws {
        let id = try addAthlete(to: makeStore())
        defaults.removeObject(forKey: "hasSeededSampleAthletes")

        let updated = makeStore(seeded: false)
        #expect(updated.athletes.map(\.id) == [id])
        _ = try updated.delete(id: id)
        #expect(makeStore(seeded: false).athletes.isEmpty)
    }
}

@MainActor
struct UnlinkedVideoTests {

    private let stack = CoreDataStack(storeURL: temporaryStoreURL())
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let store: AthleteStore

    init() throws {
        let defaults = try #require(UserDefaults(suiteName: "UnlinkedVideoTests-\(UUID().uuidString)"))
        defaults.set(true, forKey: "hasSeededSampleAthletes")
        store = AthleteStore(stack: stack, defaults: defaults, videoDirectory: folder)
    }

    /// Creates a file, `age` seconds old.
    @discardableResult
    private func makeFile(_ name: String, age: Double = 0) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try Data([0]).write(to: url)
        try FileManager.default.setAttributes([.creationDate: Date(timeIntervalSinceNow: -age)], ofItemAtPath: url.path)
        return url
    }

    private func addAthlete() throws -> UUID {
        let athlete = Athlete(firstName: "Ann", lastName: "Lee", event: .longJump, height: 1.7)
        try store.add(athlete)
        return athlete.id
    }

    private func unlinkedNames() throws -> [String] {
        try store.unlinkedVideoURLs().map(\.lastPathComponent)
    }

    @Test func aMissingFolderMeansNone() throws {
        #expect(try store.unlinkedVideoURLs().isEmpty)
    }

    @Test func listsOnlyUnlinkedRecordingsNewestFirst() throws {
        let id = try addAthlete()
        for name in ["jump_kept.mov", "jump_analyzed.mov", "jump_oldpath.mov", "other.mov", "jump_note.txt"] {
            try makeFile(name)
        }
        try makeFile("jump_old.mov", age: 100)
        try makeFile("jump_new.mov", age: 10)
        try makeFile("jump_middle.mov", age: 50)

        try store.addVideo(folder.appendingPathComponent("jump_kept.mov"), toAthleteID: id)
        // Only an analysis refers to this one, and older versions saved full paths.
        let analysis = JumpAnalysisEntity(context: stack.context)
        analysis.videoPath = "/var/mobile/OLD-ID/Documents/JumpVideos/jump_analyzed.mov"
        let request: NSFetchRequest<AthleteEntity> = AthleteEntity.fetchRequest()
        let athlete = try #require(stack.context.fetch(request).first)
        athlete.videoURLsData = (athlete.videoURLsData ?? []) + ["/var/mobile/OLD-ID/Documents/JumpVideos/jump_oldpath.mov"]
        try stack.saveContext()

        #expect(try unlinkedNames() == ["jump_new.mov", "jump_middle.mov", "jump_old.mov"])
    }

    @Test func aRecordingInProgressIsNotListed() throws {
        let url = try makeFile("jump_a.mov")
        store.recordingWillStart(at: url)
        #expect(try unlinkedNames().isEmpty)
        #expect(throws: AthleteStoreError.videoNotUnlinked) { try store.deleteUnlinkedVideo(url) }
        store.recordingDidEnd(at: url)
        #expect(try unlinkedNames() == ["jump_a.mov"])
    }

    @Test func aFolderThatCannotBeReadIsAnError() throws {
        try Data([0]).write(to: folder)     // a file where the folder should be
        #expect(throws: AthleteStoreError.videosNotChecked) { try store.unlinkedVideoURLs() }
    }

    @Test func aDatabaseThatCannotBeReadIsAnError() throws {
        let url = try makeFile("jump_a.mov")
        let coordinator = stack.persistentContainer.persistentStoreCoordinator
        for persistentStore in coordinator.persistentStores { try coordinator.remove(persistentStore) }
        #expect(throws: AthleteStoreError.videosNotChecked) { try store.unlinkedVideoURLs() }
        #expect(throws: AthleteStoreError.videosNotChecked) { try store.deleteUnlinkedVideo(url) }
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test func assigningListsTheVideoUnderTheAthlete() throws {
        let id = try addAthlete()
        let url = try makeFile("jump_a.mov")
        try store.assignUnlinkedVideo(url, toAthleteID: id)
        #expect(try unlinkedNames().isEmpty)
        #expect(store.athletes[0].unanalyzedVideoURLs.map(\.lastPathComponent) == ["jump_a.mov"])

        // A second window must not give the same file to someone else.
        let other = try addAthlete()
        #expect(throws: AthleteStoreError.videoNotUnlinked) { try store.assignUnlinkedVideo(url, toAthleteID: other) }
    }

    @Test func deletingRechecksThatTheVideoIsUnlinked() throws {
        let id = try addAthlete()
        let assigned = try makeFile("jump_a.mov"), unwanted = try makeFile("jump_b.mov")
        try store.addVideo(assigned, toAthleteID: id)
        #expect(throws: AthleteStoreError.videoNotUnlinked) { try store.deleteUnlinkedVideo(assigned) }
        try store.deleteUnlinkedVideo(unwanted)
        #expect(FileManager.default.fileExists(atPath: assigned.path))
        #expect(!FileManager.default.fileExists(atPath: unwanted.path))
    }

    /// Other windows refresh on the last notice, which must come after the files go.
    @Test func deletingAnAthleteDoesNotLeaveVideosLookingUnlinked() throws {
        let id = try addAthlete()
        // Athlete videos are deleted from the app's own folder, so use a stand-in.
        let url = try makeFile("jump_a.mov")
        let defaults = try #require(UserDefaults(suiteName: "UnlinkedVideoTests-\(UUID().uuidString)"))
        let deleting = AthleteStore(stack: stack, defaults: defaults, videoDirectory: folder,
                                    removeFile: { _ in try FileManager.default.removeItem(at: url) })
        try deleting.addVideo(url, toAthleteID: id)

        var seen: [Int] = []
        let observer = NotificationCenter.default.addObserver(forName: AthleteStore.didChange, object: deleting, queue: nil) { _ in
            MainActor.assumeIsolated { seen.append((try? deleting.unlinkedVideoURLs().count) ?? -1) }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        #expect(try deleting.delete(id: id) == 0)
        #expect(seen.last == 0)
    }

    @Test func theScreenShowsVideosAndAnEmptyState() throws {
        let url = try makeFile("jump_a.mov")
        let screen = UnlinkedVideosViewController(store: store)
        screen.loadViewIfNeeded()
        screen.viewWillAppear(false)
        #expect(texts(in: screen.view).contains("Assign to Athlete"))
        try store.deleteUnlinkedVideo(url)
        #expect(!texts(in: screen.view).contains("Assign to Athlete"))
        #expect(texts(in: screen.view).contains { $0.hasPrefix("No unlinked videos") })
    }

    private func texts(in view: UIView) -> [String] {
        if let button = view as? UIButton { return [button.title(for: .normal)].compactMap(\.self) }
        if let label = view as? UILabel { return [label.text].compactMap(\.self) }
        return view.subviews.flatMap(texts)
    }
}

@MainActor
struct MigrationTests {

    /// Opens a store written by each earlier model with the current one.
    @Test(arguments: ["JumpersEdge", "JumpersEdgeV2", "JumpersEdgeV3", "JumpersEdgeV4", "JumpersEdgeV5"])
    func olderStoresOpenWithTheirData(version: String) throws {
        let storeURL = temporaryStoreURL()
        let hasAnalyses = version != "JumpersEdge"
        try writeStore(version: version, to: storeURL, hasAnalyses: hasAnalyses)

        let defaults = try #require(UserDefaults(suiteName: "MigrationTests-\(UUID().uuidString)"))
        let store = AthleteStore(stack: CoreDataStack(storeURL: storeURL), defaults: defaults)

        let athlete = try #require(store.athletes.first)
        #expect(store.athletes.count == 1)
        #expect(athlete.name == "Ann Lee")
        #expect(athlete.videoURLs.map(\.lastPathComponent) == ["old.mov"])
        guard hasAnalyses else { return }

        // Takeoff angles from V2 and V3 are dropped; strides start at 0 there. From
        // V4 on strides are kept, except values too large to be one.
        let hadAngles = version == "JumpersEdgeV2" || version == "JumpersEdgeV3"
        #expect(athlete.jumpAnalyses.map(\.strideLength) == (hadAngles ? [0, 0] : [2.2, 0]))
        for jump in athlete.jumpAnalyses {
            #expect(jump.approachSpeed == 7.5)
            #expect(jump.topSpeed == 0)
            #expect(jump.boardSpeed == nil)
            #expect(jump.strideVariation == nil)
        }
    }

    private func writeStore(version: String, to url: URL, hasAnalyses: Bool) throws {
        let models = try #require(Bundle(for: CoreDataStack.self).url(forResource: "JumpersEdge", withExtension: "momd"))
        let model = try #require(NSManagedObjectModel(contentsOf: models.appendingPathComponent("\(version).mom")))
        // Plain objects, so these entities don't compete with the app's classes.
        model.entities.forEach { $0.managedObjectClassName = "NSManagedObject" }

        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        let persistentStore = try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url)
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator

        let athlete = NSEntityDescription.insertNewObject(forEntityName: "AthleteEntity", into: context)
        athlete.setValue("Ann", forKey: "firstName")
        athlete.setValue("Lee", forKey: "lastName")
        athlete.setValue(Date(), forKey: "createdAt")
        athlete.setValue(["old.mov"], forKey: "videoURLsData")
        if hasAnalyses {
            for (index, stride) in [2.2, 45].enumerated() {
                let analysis = NSEntityDescription.insertNewObject(forEntityName: "JumpAnalysisEntity", into: context)
                let strideKey = analysis.entity.attributesByName["strideLength"] == nil ? "takeoffAngle" : "strideLength"
                analysis.setValue(stride, forKey: strideKey)
                analysis.setValue(7.5, forKey: "approachSpeed")
                analysis.setValue(Date(timeIntervalSince1970: Double(index)), forKey: "date")
                analysis.setValue(athlete, forKey: "athlete")
            }
        }
        try context.save()
        try coordinator.remove(persistentStore)
    }
}

private func temporaryStoreURL() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).sqlite")
}
