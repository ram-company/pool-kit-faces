import Foundation
import Synchronization

// One line at a time on stdout, whichever request finishes first.
let output = Mutex(FileHandle.standardOutput)
let connector = Connector { line in output.withLock { try? $0.write(contentsOf: line) } }

// Reads run side by side, as many as the hello's concurrency lets pool send; stdin closing ends the program.
await withTaskGroup(of: Void.self) { group in
    do {
        for try await line in FileHandle.standardInput.bytes.lines {
            group.addTask { await connector.handle(Data(line.utf8)) }
        }
    } catch {
        FileHandle.standardError.write(Data("pool-faces-desertant: stdin could not be read: \(error)\n".utf8))
    }
}
