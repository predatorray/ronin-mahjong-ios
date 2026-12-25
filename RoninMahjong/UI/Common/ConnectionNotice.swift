import SwiftUI

/// Over the screen while the connection to the room is missing.
struct ConnectionNotice: View {
    var title: String
    var text: String
    var atTop = true
    var retry: () -> Void
    @Environment(\.metrics) private var m
    @Environment(\.localizer) private var t

    var body: some View {
        HStack(spacing: m(12)) {
            Image(systemName: "wifi.exclamationmark").font(.system(size: m(20), weight: .bold))
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.cute(m(15), .heavy))
                Text(text).font(.cute(m(12), .semibold)).lineLimit(2)
            }
            CandyButton(title: t("table.reconnect"), candy: .honey, size: 13, action: retry)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, m(18))
        .padding(.vertical, m(8))
        .background(Capsule().fill(Color(hex: 0xb23a52)))
        .padding(.top, max(m(10), m.safe.top))
        .padding(.bottom, max(m(10), m.safe.bottom))
        .padding(.horizontal, m.sideInset)
        .frame(width: m.size.width, height: m.size.height, alignment: atTop ? .top : .bottom)
    }
}
