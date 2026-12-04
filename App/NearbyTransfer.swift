import SwiftUI
import CryptoKit
import MultipeerConnectivity

// Both phones must be in this screen. The code is never sent over discovery or
// in an invitation. The receiving user reviews the snapshot before committing it.
final class NearbyTransfer: NSObject, ObservableObject, MCSessionDelegate, MCNearbyServiceBrowserDelegate, MCNearbyServiceAdvertiserDelegate {
    private static let service = "fitness-journal"
    private let identity = MCPeerID(displayName: "Journal-" + UUID().uuidString.prefix(4))
    private lazy var session = MCSession(peer: identity, securityIdentity: nil, encryptionPreference: .required)
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var outgoing: Data?
    private var selected: MCPeerID?
    @Published private(set) var peers: [MCPeerID] = []
    @Published private(set) var code = ""
    @Published private(set) var active = false
    @Published private(set) var message = ""
    @Published var incoming: Data?
    var label: String { identity.displayName }

    func receive() {
        stop()
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        code = String((0..<16).compactMap { _ in alphabet.randomElement() })
        let adv = MCNearbyServiceAdvertiser(peer: identity, discoveryInfo: nil, serviceType: Self.service)
        advertiser = adv
        adv.delegate = self
        session.delegate = self
        active = true
        message = "Waiting for the sending phone."
        adv.startAdvertisingPeer()
    }
    func browse() {
        stop()
        let browser = MCNearbyServiceBrowser(peer: identity, serviceType: Self.service)
        self.browser = browser
        browser.delegate = self
        session.delegate = self
        active = true
        message = "Looking for a receiving phone nearby…"
        browser.startBrowsingForPeers()
    }
    func send(to peer: MCPeerID, code: String, data: AppData) {
        do {
            guard let browser, peers.contains(peer) else { return }
            let normalized = code.uppercased().filter { !$0.isWhitespace && $0 != "-" }
            guard normalized.count == 16 else { message = "Enter all 16 characters from the receiving phone."; return }
            let bytes = try Archive.encode(data)
            guard bytes.count <= Archive.limit else { throw StorageError.oversized }
            let box = try AES.GCM.seal(bytes, using: key(normalized))
            outgoing = box.combined
            selected = peer
            browser.invitePeer(peer, to: session, withContext: nil, timeout: 30)
            message = "Connecting to \(peer.displayName)…"
        } catch { message = error.localizedDescription }
    }
    func stop() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        advertiser = nil
        browser = nil
        session.disconnect()
        peers = []
        outgoing = nil
        selected = nil
        code = ""
        active = false
        message = ""
    }
    private func key(_ text: String) -> SymmetricKey { SymmetricKey(data: SHA256.hash(data: Data(text.utf8))) }
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        DispatchQueue.main.async {
            let accept = self.advertiser === advertiser && self.selected == nil && self.active
            if accept { self.selected = peerID }
            invitationHandler(accept, accept ? self.session : nil)
        }
    }
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        DispatchQueue.main.async { self.stop(); self.message = error.localizedDescription }
    }
    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        DispatchQueue.main.async { self.stop(); self.message = error.localizedDescription }
    }
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String:String]?) {
        DispatchQueue.main.async { if self.browser === browser && !self.peers.contains(peerID) { self.peers.append(peerID) } }
    }
    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async { self.peers.removeAll { $0 == peerID } }
    }
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            guard self.active, self.selected == peerID else { return }
            if state == .notConnected {
                self.selected = nil
                self.outgoing = nil
                self.message = "Connection closed. You can try again."
            } else if state == .connected, let bytes = self.outgoing {
                do {
                    try session.send(bytes, toPeers: [peerID], with: .reliable)
                    self.outgoing = nil
                    self.message = "Snapshot sent. Confirm the journal on the receiving phone."
                } catch { self.message = error.localizedDescription }
            }
        }
    }
    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            guard self.active, self.advertiser != nil, self.selected == peerID else { return }
            do {
                guard data.count <= Archive.limit + 64 else { throw StorageError.oversized }
                let plaintext = try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: self.key(self.code))
                _ = try Archive.decode(plaintext)
                self.stop()
                self.incoming = plaintext
                self.message = "Snapshot received. Review it before applying."
            } catch {
                self.stop()
                self.message = "Transfer could not be verified. Generate a new code and try again."
            }
        }
    }
    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}

struct NearbyTransferView: View {
    @StateObject private var transfer = NearbyTransfer()
    @EnvironmentObject var store: AppStore
    @State private var code = ""
    @State private var replace = false
    var body: some View {
        Form {
            Section {
                if !transfer.active && transfer.incoming == nil {
                    Button("Receive from my other phone") { transfer.receive() }
                    Button("Send this journal") { transfer.browse() }
                } else if transfer.active {
                    if !transfer.code.isEmpty {
                        LabeledContent("This phone", value: transfer.label)
                        Text(transfer.code).font(.title3.monospaced()).textSelection(.enabled)
                        Text("Enter this one-time code on your sending phone.").font(.footnote)
                    } else {
                        TextField("Code on receiving phone",text:$code).textInputAutocapitalization(.characters).autocorrectionDisabled()
                        ForEach(transfer.peers, id: \.self) { peer in
                            Button("Send to \(peer.displayName)") { transfer.send(to:peer,code:code,data:store.data) }
                        }
                    }
                    Button("Stop transfer") { transfer.stop(); code = "" }
                }
                if !transfer.message.isEmpty { Text(transfer.message).foregroundStyle(.secondary) }
            } footer: { Text("Keep both phones nearby and open this screen on each. Sending copies the full journal, including health readings and routes. The receiving phone keeps a restore point before replacement.") }
            if let bytes = transfer.incoming, let journal = try? Archive.decode(bytes) {
                Section("Incoming journal") {
                    LabeledContent("Completed workouts",value:"\(journal.training.history.count)")
                    LabeledContent("Other activities",value:"\(journal.activity.records.count)")
                    LabeledContent("Food entries",value:"\(journal.nutrition.entries.count)")
                    Button("Replace this journal") { replace = true }
                    Button("Discard received copy",role:.destructive) { transfer.incoming = nil; transfer.stop() }
                }
            }
        }.darkListStyle().navigationTitle("Nearby journal transfer").onDisappear { transfer.stop() }
        .confirmationDialog("Use the incoming journal on this phone?",isPresented:$replace) {
            Button("Replace and keep restore point",role:.destructive) {
                if let bytes = transfer.incoming { store.restore(bytes); if store.issue == nil { transfer.incoming = nil } }
            }
        }
    }
}
