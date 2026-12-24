import AppKit
import SwiftUI

extension Episode {
    func matchesSearch(_ query: String) -> Bool {
        query.isEmpty || [draft.title, options.hostA, options.solo ? "" : options.hostB]
            .contains { $0.localizedCaseInsensitiveContains(query) }
            || draft.sections.contains { $0.title.localizedCaseInsensitiveContains(query) }
    }
}

struct LibraryPage: View {
    @ObservedObject var vm: Studio
    @FSState private var search = ""
    @FocusState private var filtering: Bool
    @AppStorage("lastPlayed") private var lastPlayed = ""
    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func matches(_ ep: Episode) -> Bool {
        ep.matchesSearch(query)
    }

    private var feature: Episode? {
        guard query.isEmpty else { return nil }
        if vm.docked, let episode = vm.current { return episode }
        let pending = vm.library.filter { $0.position > 1 && $0.duration - $0.position > 1 && $0.finished }
        return pending.first { $0.id.uuidString == lastPlayed } ?? pending.first ?? vm.library.first
    }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.width < 940 || geo.size.height < 595
            let hero = feature
            let groups = vm.episodeGroups
            let featuredGroup = groups.first { $0.id == hero?.episodeID }
            let rest = groups.filter { $0.id != hero?.episodeID && $0.editions.contains(where: matches) }
            VStack(alignment: .leading, spacing: compact ? 15 : 23) {
                HStack(spacing: 16) {
                    Text("Episodes").folioHeading(compact ? 34 : 41)
                    Spacer()
                    if !vm.library.isEmpty { searchField.frame(width: compact ? 206 : 253) }
                    Button(action: vm.home) { Label("New episode", systemImage: "plus") }
                        .buttonStyle(InkButton(small: true, secondary: true))
                }
                if vm.library.isEmpty {
                    welcome(compact)
                } else if rest.isEmpty && hero == nil {
                    ContentUnavailableView.search(text: query)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: compact ? 15 : 21) {
                            if let hero {
                                featured(hero, editions: featuredGroup?.editions ?? [hero], compact: compact)
                            }
                            if !rest.isEmpty {
                                Text(hero == nil ? "Search results" : "More episodes")
                                    .eyebrow().foregroundStyle(Color.captionInk).padding(.top, 4)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: compact ? 199 : 213), spacing: 20, alignment: .top)],
                                          alignment: .leading, spacing: 24) {
                                    ForEach(rest) { group in
                                        if let ep = group.editions.first(where: matches) {
                                            card(ep, editions: group.editions, compact: compact)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 2).padding(.bottom, 18)
                    }
                }
            }
            .padding(.horizontal, compact ? 30 : 46).padding(.top, compact ? 22 : 29)
            .frame(maxWidth: 1350).frame(maxWidth: .infinity)
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.captionInk)
            TextField("Search episodes", text: $search)
                .help("Find a title, a host or a chapter (⌘F)")
                .textFieldStyle(.plain).focused($filtering)
                .onExitCommand { search = ""; filtering = false }
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 13).frame(height: 39)
        .background(Color.panelInk, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(filtering ? Color.ember : Color.clear))
        .background(Button("") { filtering = true }.keyboardShortcut("f").opacity(0).accessibilityHidden(true))
    }

    private func welcome(_ compact: Bool) -> some View {
        HStack(spacing: compact ? 37 : 55) {
            let width: CGFloat = compact ? 285 : 365
            Cover(seed: "sample", name: Episode.demo.draft.title, subtitle: "·  1:32", action: vm.sample)
                .frame(width: width, height: width)
            VStack(alignment: .leading, spacing: 15) {
                Text("Your library").eyebrow().foregroundStyle(Color.captionInk)
                Text("Start with a listen.").folioTitle(compact ? 31 : 39)
                Text("Try a 92-second story about six lunch bills and one very expensive order of oysters. Your own drafts and recordings will appear here.")
                    .font(.system(size: 16)).lineSpacing(4).foregroundStyle(Color.ink.opacity(0.76))
                    .fixedSize(horizontal: false, vertical: true)
                Button("Add your first source") { vm.home(); vm.browse() }.buttonStyle(InkButton(small: true))
            }.frame(maxWidth: 358, alignment: .leading)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func featured(_ ep: Episode, editions: [Episode], compact: Bool) -> some View {
        let side: CGFloat = compact ? 133 : 166
        let inProgress = ep.finished && ep.position > 1 && ep.duration - ep.position > 1
        let inBar = vm.docked && vm.current?.id == ep.id
        let label = inBar ? "In the player" : inProgress ? "Continue listening" : (ep.finished ? "Latest episode" : "Latest draft")
        let verb = inBar ? "Open player" : inProgress ? "Resume" : (ep.finished ? "Play" : "Edit draft")
        return HStack(spacing: compact ? 20 : 28) {
            Button { vm.pick(ep) } label: {
                Landscape(seed: ep.key).frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: 13))
                    .shadow(color: .black.opacity(0.13), radius: 7, y: 4)
            }.buttonStyle(.plain).accessibilityLabel("Open " + ep.draft.title)
            VStack(alignment: .leading, spacing: compact ? 8 : 12) {
                HStack {
                    Text(label).eyebrow().foregroundStyle(Color.lapis)
                    editionMenu(editions)
                }
                Button { vm.pick(ep) } label: {
                    Text(ep.draft.title).folioTitle(compact ? 29 : 36).lineLimit(2)
                        .minimumScaleFactor(0.73).multilineTextAlignment(.leading)
                }.buttonStyle(.plain)
                HStack(spacing: 8) {
                    HostPair(hostA: ep.options.hostA, hostB: ep.options.hostB, solo: ep.options.solo, size: 24)
                    Text(names(ep)).lineLimit(1)
                    Text("·").foregroundStyle(Color.captionInk)
                    Text(ep.finished ? stamp(ep.duration) : "\(ep.words) words").foregroundStyle(Color.captionInk)
                }.font(.system(size: 13.5, weight: .medium))
                if inProgress && !inBar {
                    HStack(spacing: 11) {
                        GeometryReader { proxy in
                            Capsule().fill(Color.ink.opacity(0.14)).overlay(alignment: .leading) {
                                Capsule().fill(Color.played).frame(width: proxy.size.width * min(1, ep.position / max(1, ep.duration)))
                            }
                        }.frame(height: 5)
                        Text(stamp(ep.duration - ep.position) + " left").font(.caption.monospacedDigit()).foregroundStyle(Color.captionInk)
                    }.frame(maxWidth: 435)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 14) {
                menu(ep)
                Spacer(minLength: 0)
                Button {
                    vm.pick(ep)
                    if vm.page == .play && !inBar { vm.deck.play() }
                } label: {
                    Label(verb, systemImage: inBar ? "arrow.up.left.and.arrow.down.right" : ep.finished ? "play.fill" : "pencil")
                }.buttonStyle(InkButton(small: true))
            }.frame(height: side - 8)
        }
        .padding(compact ? 15 : 20)
        .background(Color.blueWash, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.border.opacity(0.52)))
    }

    private func card(_ ep: Episode, editions: [Episode], compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { vm.pick(ep) } label: {
                Color.clear.aspectRatio(compact ? 1.72 : 1.55, contentMode: .fit)
                    .overlay { Landscape(seed: ep.key).aspectRatio(1.25, contentMode: .fill) }
                    .clipShape(RoundedRectangle(cornerRadius: 13))
                    .overlay(alignment: .bottomLeading) {
                        Label(ep.finished ? stamp(ep.duration) : "Draft", systemImage: ep.finished ? "play.fill" : "pencil")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.white).padding(.horizontal, 10).padding(.vertical, 6)
                            .background(.black.opacity(0.34), in: Capsule()).padding(10)
                    }
            }.buttonStyle(.plain).accessibilityLabel("Open " + ep.draft.title)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Button { vm.pick(ep) } label: {
                    Text(ep.draft.title).font(.system(size: compact ? 18 : 20, weight: .medium, design: .serif))
                        .lineLimit(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }.buttonStyle(.plain)
                Spacer(minLength: 1)
                menu(ep)
            }
            HStack(spacing: 5) {
                Text(names(ep)).lineLimit(1)
                Text("·")
                Text(ep.created, format: .dateTime.month(.abbreviated).day()).fixedSize()
            }.font(.system(size: 12)).foregroundStyle(Color.captionInk)
            editionMenu(editions)
        }
    }

    @ViewBuilder
    private func editionMenu(_ editions: [Episode]) -> some View {
        if editions.count > 1 {
            Menu("\(editions.count) editions") {
                ForEach(Array(editions.enumerated()), id: \.element.id) { index, edition in
                    let kind = edition.originalID == nil ? "Original" : "Edition \(editions.count - index)"
                    let length = edition.finished ? stamp(edition.duration) : "Draft · " + stamp(Double(edition.options.seconds))
                    Menu("\(kind) · \(edition.draft.title) · \(length)") {
                        editionActions(edition)
                    }
                }
            }
            .menuStyle(.borderlessButton).fixedSize().foregroundStyle(Color.lapis)
        }
    }

    private func names(_ ep: Episode) -> String {
        (ep.follows.map { "Part \($0.part) · " } ?? "")
            + (ep.options.solo ? ep.options.hostA : ep.options.hostA + " & " + ep.options.hostB)
    }

    private func menu(_ ep: Episode) -> some View {
        Menu {
            editionActions(ep)
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 15, weight: .semibold)).frame(width: 25, height: 22)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Episode actions")
    }

    @ViewBuilder
    private func editionActions(_ ep: Episode) -> some View {
        Button("Open") { vm.pick(ep) }
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([ep.file ?? ep.dir]) }
        Divider()
        Button("Move to Trash", role: .destructive) {
            if vm.check("Move this edition to the Trash?", ep.draft.title, "Move to Trash") {
                do {
                    try FileManager.default.trashItem(at: ep.dir, resultingItemURL: nil)
                    if vm.current?.id == ep.id {
                        vm.closePlayer()
                        vm.current = nil
                    }
                    vm.library.removeAll { $0.id == ep.id }
                    vm.defaults.removeObject(forKey: "pos." + ep.id.uuidString)
                    if lastPlayed == ep.id.uuidString { lastPlayed = "" }
                } catch { vm.problem = error.localizedDescription }
            }
        }
    }
}
