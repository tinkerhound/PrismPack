import Foundation

/// The processor this Mac has. PrismPack is one universal app, so what it
/// offers to download depends on the Mac, not on how it was built.
enum Processor: Sendable {
    case appleSilicon, intel

    /// Asked of the hardware: the Intel half can also run on Apple silicon
    /// (through Rosetta), and must still pick Apple silicon downloads there.
    static let current: Processor = {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let found = sysctlbyname("hw.optional.arm64", &value, &size, nil, 0) == 0
        return found && value == 1 ? .appleSilicon : .intel
    }()

    /// Whether an app built for these architectures opens here. Apple silicon
    /// also takes Intel apps (Rosetta). Unknown (a script, say) counts as yes.
    func runs(architectures: [Int]?) -> Bool {
        guard self == .intel, let architectures, !architectures.isEmpty else { return true }
        return architectures.contains(NSBundleExecutableArchitectureX86_64)
    }

    /// Stops an update from replacing a working app with one that can't open.
    static func requireRuns(_ app: URL) throws {
        let architectures = Bundle(url: app)?.executableArchitectures?.map(\.intValue)
        guard current.runs(architectures: architectures) else {
            throw PrismPackError.commandFailed(
                "Update refused",
                output: "This version only runs on Macs with Apple silicon, and this Mac has an Intel processor. Nothing was installed.")
        }
    }
}
