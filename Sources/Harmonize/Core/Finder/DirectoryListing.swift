//
//  DirectoryListing.swift
//  Harmonize
//
//  Copyright 2026 Perry Street Software Inc.

//  Licensed under the Apache License, Version 2.0 (the "License");
//  you may not use this file except in compliance with the License.
//  You may obtain a copy of the License at

//  http://www.apache.org/licenses/LICENSE-2.0

//  Unless required by applicable law or agreed to in writing, software
//  distributed under the License is distributed on an "AS IS" BASIS,
//  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and
//  limitations under the License.
//

import Foundation

/// The Swift files and the folders below a directory, without hidden items.
///
/// Many scopes start from the same directory or from a folder inside it. A listing is reused for both,
/// so a new scope rarely reads the disk again.
internal struct DirectoryListing {
    struct SwiftFile {
        let url: URL
        let pathComponents: [String]
    }

    let swiftFiles: [SwiftFile]

    /// Every parent folder comes before its subfolders.
    let folders: [URL]

    private static let lock = NSLock()
    private static var listings: [String: DirectoryListing] = [:]

    static func of(_ directory: URL) -> DirectoryListing {
        lock.lock()
        defer { lock.unlock() }

        if let listing = listings[directory.path] { return listing }

        let listing = listings.values.lazy.compactMap { $0.listing(of: directory) }.first ?? DirectoryListing(directory)
        listings[directory.path] = listing
        return listing
    }

    /// The items of this listing that are inside the given folder, or nil if the listing does not contain it.
    private func listing(of folder: URL) -> DirectoryListing? {
        guard folders.contains(where: { $0.path == folder.path }) else { return nil }

        let prefix = folder.path + "/"
        return DirectoryListing(
            swiftFiles: swiftFiles.filter { $0.url.path.hasPrefix(prefix) },
            folders: folders.filter { $0.path.hasPrefix(prefix) }
        )
    }

    private init(swiftFiles: [SwiftFile], folders: [URL]) {
        self.swiftFiles = swiftFiles
        self.folders = folders
    }

    private init(_ directory: URL) {
        let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )

        var swiftFiles = [SwiftFile]()
        var folders = [URL]()

        while let url = enumerator?.nextObject() as? URL {
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                folders.append(url)
            } else if !url.hasDirectoryPath, url.pathExtension == "swift" {
                swiftFiles.append(SwiftFile(url: url, pathComponents: url.standardizedFileURL.pathComponents))
            }
        }

        self.swiftFiles = swiftFiles
        self.folders = folders
    }
}
