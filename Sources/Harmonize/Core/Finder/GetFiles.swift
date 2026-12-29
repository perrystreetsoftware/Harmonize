//
//  GetFiles.swift
//  Harmonize
//
//  Copyright 2024 Perry Street Software Inc.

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

/// The internal implementation responsible for Swift File lookup through the source.
internal final class GetFiles {
    internal let workingDirectory: URL
    internal let config: Config

    init(_ file: StaticString) {
        do {
            self.workingDirectory = try ResolveProjectWorkingDirectory()(file)
        } catch let error as Config.FileError {
            fatalError(error.description)
        } catch {
            fatalError("Unable to resolve the project working directory due to \(error.localizedDescription).")
        }
        
        self.config = Config(file: file)
    }
    
    init(_ workingDirectory: URL) {
        self.workingDirectory = workingDirectory
        self.config = Config(excludePaths: [])
    }
    
    internal func callAsFunction(
        folder: String?,
        inclusions: [String],
        exclusions: [String]
    ) -> [SwiftSourceCode] {
        var url = workingDirectory
        
        if let folder = folder, !folder.isEmpty {
            url = workingDirectory.appendingPathComponent(folder).standardized
            
            var isDirectory: ObjCBool = false
            
            let pathExistsAndIsDirectory = FileManager.default.fileExists(
                atPath: url.path,
                isDirectory: &isDirectory
            ) && isDirectory.boolValue
            
            if !pathExistsAndIsDirectory {
                return getFolders(
                    in: workingDirectory,
                    containing: folder
                )
                .flatMap { folder in
                    findSwiftFiles(
                        url: folder,
                        inclusions: inclusions,
                        exclusions: exclusions
                    )
                }
            }
        }
        
        return findSwiftFiles(url: url, inclusions: inclusions, exclusions: exclusions)
    }
    
    private func findSwiftFiles(
        url: URL,
        inclusions: [String],
        exclusions: [String]
    ) -> [SwiftSourceCode] {
        let baseComponents = url.standardizedFileURL.pathComponents
        let urls = DirectoryListing.of(url).swiftFiles
            .filter {
                includes(
                    file: $0,
                    baseComponents: baseComponents,
                    inclusions: inclusions,
                    exclusions: config.excludePaths + exclusions
                )
            }
            .map(\.url)

        guard !urls.isEmpty else { return [] }
        
        var files = [SwiftSourceCode]()
        
        let queue = DispatchQueue(label: "harmonize.files.sync")

        DispatchQueue.concurrentPerform(iterations: urls.count) { index in
            if let file = SwiftSourceCode(url: urls[index]) {
                queue.sync {
                    files.append(file)
                }
            }
        }

        return files
    }
    
    private func includes(
        file: DirectoryListing.SwiftFile,
        baseComponents: [String],
        inclusions: [String],
        exclusions: [String]
    ) -> Bool {
        let relativeComponents = file.pathComponents.starts(with: baseComponents)
            ? Array(file.pathComponents.dropFirst(baseComponents.count))
            : file.pathComponents
        
        func fileOrParentIsContainedInArray(array: [String]) -> Bool {
            array.contains { element in
                if element.hasSuffix(".swift") {
                    return element == file.url.lastPathComponent
                }
                if element.hasSuffix("*") {
                    let regexPattern = "^" + NSRegularExpression.escapedPattern(for: element)
                        .replacingOccurrences(of: "\\*", with: ".*") + "$"

                    return file.url.lastPathComponent.range(of: regexPattern, options: .regularExpression) != nil
                }

                return relativeComponents.contains { $0.hasSuffix(element) }
            }
        }
        
        if fileOrParentIsContainedInArray(array: exclusions) {
            return false
        }

        if !inclusions.isEmpty {
            return fileOrParentIsContainedInArray(array: inclusions)
        }
                
        return true
    }
    
    /// The class responsible for looking through a given directory URL
    /// and finding all folders matching the given path component.
    ///
    /// Mostly useful for modularized projects aiming to lint specific repeating folders in different modules.
    private func getFolders(
        in directory: URL,
        containing pathComponent: String
    ) -> [URL] {
        var folders = [URL]()

        for folder in DirectoryListing.of(directory).folders {
            let isInsideLastMatch = folders.last.map { folder.pathComponents.starts(with: $0.pathComponents) } ?? false

            if !isInsideLastMatch, folder.pathComponents.joined(separator: "/").contains(pathComponent) {
                folders.append(folder)
            }
        }

        return folders
    }
}
