import Foundation

/// Pure selection rules for batch actions, protecting the designated MAIN account.
public enum BatchSelection {
    /// Accounts safe to launch or stop in a batch: excludes a live MAIN account.
    public static func launchable(_ instances: [RobloxInstance], mainAccountID: UUID?) -> [RobloxInstance] {
        guard let main = mainAccountID, instances.contains(where: { $0.id == main }) else {
            return instances
        }
        return instances.filter { $0.id != main }
    }
}
