import Foundation
import Testing
import UserNotifications
@testable import PrismPack

struct NotificationDisplayTests {
    @Test func unknownStatusIsNeitherOnNorOff() {
        #expect(NotificationDisplay(nil) == .checking)
    }

    @Test func knownStatusesMapToOnOrOff() {
        #expect(NotificationDisplay(.authorized) == .on)
        #expect(NotificationDisplay(.provisional) == .on)
        #expect(NotificationDisplay(.denied) == .off)
        #expect(NotificationDisplay(.notDetermined) == .off)
    }
}

struct FullDiskAccessPanelTests {
    @Test func growsToFitContent() {
        #expect(FullDiskAccess.panelHeight(fitting: 612.3, available: 900) == 613)
    }

    @Test func neverSmallerThanBefore() {
        #expect(FullDiskAccess.panelHeight(fitting: 200, available: 900) == 360)
    }

    @Test func cappedToScreen() {
        #expect(FullDiskAccess.panelHeight(fitting: 1200, available: 700) == 700)
        #expect(FullDiskAccess.panelHeight(fitting: 1200, available: 100) == 360)
    }
}
