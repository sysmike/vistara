import Foundation
import Security
import Testing

/// What the running app is allowed, read from its own signature. The tests
/// run inside the app, so this is the app's signature.
@Suite
struct EntitlementsTests {
    private func entitlement(_ name: String) -> CFTypeRef? {
        guard let task = SecTaskCreateFromSelf(nil) else { return nil }
        return SecTaskCopyValueForEntitlement(task, name as CFString, nil)
    }

    @Test
    func theAppIsSandboxed() {
        #expect(entitlement("com.apple.security.app-sandbox") as? Bool == true)
    }

    /// Shared folders: chosen in the open panel and kept with bookmarks.
    @Test
    func chosenFoldersCanBeUsedAndKept() {
        #expect(entitlement("com.apple.security.files.user-selected.read-write") as? Bool == true)
        #expect(entitlement("com.apple.security.files.bookmarks.app-scope") as? Bool == true)
    }

    /// What the remote computer prints goes through the print panel.
    @Test
    func theAppMayPrint() {
        #expect(entitlement("com.apple.security.print") as? Bool == true)
    }

    /// The remote computer reaches the Mac's smart card readers through
    /// macOS's smart card service (docs/DESIGN.md, Smart cards).
    @Test
    func theAppMayUseSmartCards() {
        #expect(entitlement("com.apple.security.smartcard") as? Bool == true)
    }

    /// Nothing beyond what the features above need: no USB, Bluetooth,
    /// camera, or other device, and no exception to the hardened runtime.
    @Test
    func noOtherDevicesOrExceptions() {
        for name in [
            "com.apple.security.device.usb", "com.apple.security.device.bluetooth",
            "com.apple.security.device.camera", "com.apple.security.device.serial",
            "com.apple.security.cs.disable-library-validation", "com.apple.security.cs.allow-jit"
        ] {
            #expect(entitlement(name) == nil, "\(name)")
        }
    }

    /// Sound from the remote computer plays through the output only.
    @Test
    func theMicrophoneIsNeverAskedFor() {
        #expect(entitlement("com.apple.security.device.audio-input") == nil)
        #expect(entitlement("com.apple.security.device.microphone") == nil)
        #expect(Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") == nil)
    }
}
