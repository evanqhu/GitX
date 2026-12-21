import Foundation

struct GitBranch: Identifiable, Hashable, Sendable {
    var id: String { "\(isRemote ? "remote" : "local"):\(name)" }
    let name: String
    let shortName: String
    let isRemote: Bool
    let isCurrent: Bool
    let upstream: String?
    let ahead: Int
    let behind: Int
    let lastCommitHash: String
    let lastCommitSubject: String
    let lastCommitDate: Date?
}

struct GitTag: Identifiable, Hashable, Sendable {
    var id: String { name }
    let name: String
    let targetHash: String
    let message: String
    let date: Date?
}

struct GitStash: Identifiable, Hashable, Sendable {
    var id: String { ref }
    let index: Int
    let ref: String
    let message: String
    let date: Date?
}

struct GitRemote: Identifiable, Hashable, Sendable {
    var id: String { name }
    let name: String
    let fetchURL: String
    let pushURL: String
}
