import Foundation

struct VolumeInfo: Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var total: Int64
    /// Free space as Finder counts it, including what macOS can clear by itself.
    var free: Int64
    /// False for the disk inside the Mac.
    var canEject = false

    var usedPercent: Double { total <= 0 ? 0 : Double(total - min(total, free)) / Double(total) * 100 }

    /// Nil when it worked, otherwise what macOS said.
    func eject() async -> String? {
        do {
            try await FileManager.default.unmountVolume(at: URL(filePath: id), options: [.allPartitionsAndEjectDisk, .withoutUI])
            return nil
        } catch { return error.localizedDescription }
    }

    /// The startup disk first, then other disks the user can see.
    static func readAll() -> [VolumeInfo] {
        let keys: Set<URLResourceKey> = [
            .volumeNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey, .volumeIsLocalKey, .volumeIsReadOnlyKey, .volumeIsInternalKey,
        ]
        let root = URL(filePath: "/")
        let others = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: Array(keys), options: [.skipHiddenVolumes]) ?? []
        return ([root] + others.filter { $0.path != "/" }).compactMap { url in
            guard let values = try? url.resourceValues(forKeys: keys), values.volumeIsLocal == true,
                  let total = values.volumeTotalCapacity, total > 0 else { return nil }
            // Read only volumes are disk images such as installers. The startup disk is read only too.
            if url.path != "/", values.volumeIsReadOnly == true { return nil }
            // Some file systems report no "important" capacity. Use the plain figure for them.
            let important = values.volumeAvailableCapacityForImportantUsage ?? 0
            let free = important > 0 ? important : Int64(values.volumeAvailableCapacity ?? 0)
            return VolumeInfo(id: url.path, name: values.volumeName ?? url.lastPathComponent,
                              total: Int64(total), free: free, canEject: url.path != "/" && values.volumeIsInternal != true)
        }
    }
}
