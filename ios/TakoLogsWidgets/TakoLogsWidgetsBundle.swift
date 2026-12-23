import WidgetKit
import SwiftUI

@main
struct TakoLogsWidgetsBundle: WidgetBundle {
    init() { TakoFonts.register() }

    var body: some Widget {
        SessionLiveActivity()
        SessionWidget()
        ToleranceWidget()
        LockScreenWidget()
        ContactsWidget()
        AddSubstanceControl()
        OpenSessionControl()
        TakoChatControl()
    }
}
