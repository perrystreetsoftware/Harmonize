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
/// Many scopes start from the same directory. Each directory is read from the disk once per run,
/// so a new scope only filters the listing.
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

        let listing = DirectoryListing(directory)
        listings[directory.path] = listing
        return listing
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
