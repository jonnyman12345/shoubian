import SwiftUI

struct ContentView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        HStack(spacing: 0) {
            SidebarView()
            Rectangle().fill(Theme.border).frame(width: 1)
            Group {
                switch app.tool {
                case .home:
                    HomeView()
                case .ofd:
                    OFDReaderView(store: app.ofd)
                case .images:
                    ImagesToPDFView(store: app.images)
                case .idphoto:
                    IDPhotoView(store: app.idphoto)
                case .parcel:
                    ParcelView(store: app.parcel)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
        }
        .frame(minWidth: 1040, minHeight: 680)
        .background(Color.white)
        .overlay(DropHighlight(isOn: app.dropHighlight))
        .onDrop(of: [.fileURL], isTargeted: $app.dropHighlight) { providers in
            app.handleDropProviders(providers)
        }
        .onReceive(NotificationCenter.default.publisher(for: .shoubianOpenURLs)) { note in
            if let urls = note.object as? [URL] {
                app.handleDroppedURLs(urls)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .shoubianOpenIDPhoto)) { note in
            if let urls = note.object as? [URL], let u = urls.first {
                app.openIDPhoto(u)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .shoubianParcelDemo)) { _ in
            app.tool = .parcel
            app.parcel.loadDemo()
        }
        .sheet(isPresented: $app.showAbout) {
            AboutView().environmentObject(app)
        }
    }
}

struct DropHighlight: View {
    let isOn: Bool

    var body: some View {
        if isOn {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                .padding(6)
                .allowsHitTesting(false)
        }
    }
}
