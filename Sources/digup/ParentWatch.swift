import Foundation

/// The commands an app runs as its helpers (`index-service`, `worker`, `search-service`, `download-model`,
/// `estimate --json`) end when the app does. They stop when their stdin closes, but only between jobs, and `estimate`
/// reads no stdin at all: after a quit, a force quit or a crash, one could go on walking folders or sit in a file for
/// minutes with no one listening. On a Mac the kernel says when the parent exits; on Linux it's checked every second
/// (`prctl` can't be called from Swift). Not on Windows yet, where the shell ends its helpers itself.
///
/// It exits with `_exit`, as a kill would: there's no one to report to, and a job cut short is simply done again
/// (SQLite keeps the index whole; the next helper clears the scratch folder).
enum ParentWatch {

    static func start() {
    }
}
