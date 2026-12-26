import AppKit
import SwiftUI

extension Episode {
    func matchesSearch(_ query: String) -> Bool {
        query.isEmpty || [draft.title, options.hostA, options.solo ? "" : options.hostB]
            .contains { $0.localizedCaseInsensitiveContains(query) }
            || draft.sections.contains { $0.title.localizedCaseInsensitiveContains(query) }
    }
}

/// Every episode at the size of its length, set edge to edge on plain paper.
struct LibraryPage: View {
    @ObservedObject var vm: Studio
    @FSState private var search = ""
    @FocusState private var filtering: Bool
    @AppStorage("lastPlayed") private var lastPlayed = ""
    private var query: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The episode to pick up again goes first.
    private var feature: Episode? {
        guard query.isEmpty else { return nil }
        if vm.docked, let episode = vm.current { return episode }
        let pending = vm.library.filter { $0.position > 1 && $0.duration - $0.position > 1 && $0.finished }
        return pending.first { $0.id.uuidString == lastPlayed } ?? pending.first ?? vm.library.first
    }

    private struct Entry: Identifiable {
        let episode: Episode
        let editions: [Episode]
        var id: UUID { episode.episodeID }
    }

    private var entries: [Entry] {
        let groups = vm.episodeGroups
        let first = feature
        let leading = first.map { hero in
            [Entry(episode: hero, editions: groups.first { $0.id == hero.episodeID }?.editions ?? [hero])]
        } ?? []
        return leading + groups.filter { $0.id != first?.episodeID }.compactMap { group in
            group.editions.first { $0.matchesSearch(query) }.map { Entry(episode: $0, editions: group.editions) }
        }
    }

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.width < 945
            let entries = self.entries
            VStack(alignment: .leading, spacing: compact ? 12 : 16) {
                HStack(alignment: .bottom, spacing: 16) {
                    Headline("Episodes", size: compact ? 44 : 56, lines: 1, width: 104)
                    Spacer(minLength: 0)
                    if !vm.library.isEmpty { searchField.frame(width: compact ? 180 : 220) }
                    Button("New episode", action: vm.home).buttonStyle(InkButton(small: true))
                }
                if vm.library.isEmpty {
                    welcome(compact)
                } else if entries.isEmpty {
                    ContentUnavailableView.search(text: query).frame(maxHeight: .infinity)
                } else {
                    ScrollView { mosaic(entries, width: geo.size.width).padding(.bottom, 28) }
                }
            }
            .padding(.horizontal, 32).padding(.top, 6)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
    }

    private func mosaic(_ entries: [Entry], width: CGFloat) -> some View {
        let columns = Mosaic.columns(for: width)
        let cell = (width - 64) / CGFloat(columns)
        let stops = entries.map { entry in
            Mosaic.stop(for: entry.episode.finished ? entry.episode.duration : Double(entry.episode.options.seconds))
        }
        let layout = Mosaic(stops: stops, columns: columns)
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(width: width - 64, height: cell * Fold.ratio * CGFloat(layout.rows))
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                let tile = layout.tiles[index]
                EpisodeSheet(episode: entry.episode, editions: entry.editions.count, stop: stops[index], cell: cell,
                             live: vm.docked && vm.current?.id == entry.episode.id ? vm.deck : nil,
                             open: { vm.pick(entry.episode) }) { actions(entry) }
                    .frame(width: cell * CGFloat(tile.columns), height: cell * Fold.ratio * CGFloat(tile.rows))
                    .offset(x: cell * CGFloat(tile.column), y: cell * Fold.ratio * CGFloat(tile.row))
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            TextField("", text: $search, prompt: Text("Search episodes").foregroundStyle(.hint))
                .help("Find a title, a host or a chapter (⌘F)").accessibilityLabel("Search episodes")
                .focused($filtering)
                .onExitCommand { search = ""; filtering = false }
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)) }
                    .buttonStyle(.plain).accessibilityLabel("Clear search")
            }
        }
        .sheetField()
        .background(Button("") { filtering = true }.keyboardShortcut("f").opacity(0).accessibilityHidden(true))
    }

    private func welcome(_ compact: Bool) -> some View {
        let cell: CGFloat = compact ? 122 : 146
        var sample = Episode.demo
        sample.duration = 92
        return HStack(alignment: .top, spacing: compact ? 34 : 48) {
            EpisodeSheet(episode: sample, editions: 1, stop: 20, cell: cell, live: nil, open: vm.sample) { EmptyView() }
                .frame(width: cell * 2, height: cell * 2 * Fold.ratio)
            VStack(alignment: .leading, spacing: 16) {
                Headline("Start with a listen", size: compact ? 38 : 50, fitting: 380, width: 100)
                Text("Try a 92-second story about six lunch bills and one very expensive order of oysters. Your own drafts and recordings will appear here, each at the size of its length.")
                    .font(.mona(18)).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button("Play the sample", action: vm.sample).buttonStyle(InkButton(small: true))
                    Button("Add your first source") { vm.home(); vm.browse() }
                        .buttonStyle(InkButton(small: true, secondary: true))
                }
            }.frame(maxWidth: 400, alignment: .leading)
        }.padding(.top, 10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Actions

    @ViewBuilder private func actions(_ entry: Entry) -> some View {
        editionActions(entry.episode)
        if entry.editions.count > 1 {
            Divider()
            ForEach(Array(entry.editions.enumerated()), id: \.element.id) { index, edition in
                let kind = edition.originalID == nil ? "Original" : "Edition \(entry.editions.count - index)"
                let length = edition.finished ? stamp(edition.duration) : "Draft, " + stamp(Double(edition.options.seconds))
                Menu("\(kind): \(edition.draft.title), \(length)") { editionActions(edition) }
            }
        }
    }

    @ViewBuilder private func editionActions(_ ep: Episode) -> some View {
        if ep.finished {
            Button(ep.position > 1 ? "Resume" : "Play") {
                vm.pick(ep)
                if vm.page == .play { vm.deck.play() }
            }
        }
        Button(ep.finished ? "Open" : "Edit draft") { vm.pick(ep) }
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([ep.file ?? ep.dir]) }
        Divider()
        Button("Move to Trash", role: .destructive) {
            if vm.check("Move this edition to the Trash?", ep.draft.title, "Move to Trash") {
                do {
                    try ep.trashEdition()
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

/// One episode as a sheet of its own paper, turned over as far as you've heard.
private struct EpisodeSheet<Actions: View>: View {
    let episode: Episode
    let editions: Int
    let stop: Int
    let cell: CGFloat
    /// Follows the clock while this episode is in the playing bar.
    let live: Deck?
    let open: () -> Void
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        if let live { Following(deck: live) { sheet(heard: live.duration > 0 ? live.elapsed / live.duration : 0) } }
        else { sheet(heard: episode.duration > 0 ? episode.position / episode.duration : 0) }
    }

    private struct Following<Content: View>: View {
        @ObservedObject var deck: Deck
        @ViewBuilder let content: () -> Content
        var body: some View { content() }
    }

    private func sheet(heard: Double) -> some View {
        SheetTile(episode: episode, editions: editions, stop: stop, cell: cell,
                  heard: episode.finished ? min(1, max(0, heard)) : 0, open: open, actions: actions)
            .onSheet(episode.finished || episode.sample ? .of(episode.key) : .stone)
    }
}

private struct SheetTile<Actions: View>: View {
    let episode: Episode
    let editions: Int
    let stop: Int
    let cell: CGFloat
    let heard: Double
    let open: () -> Void
    @ViewBuilder let actions: () -> Actions
    @FSState private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var draft: Bool { !episode.finished && !episode.sample }
    private var offersActions: Bool { ObjectIdentifier(Actions.self) != ObjectIdentifier(EmptyView.self) }
    private var summary: String {
        let day = episode.created.formatted(date: .abbreviated, time: .omitted)
        return "\(episode.draft.title)\n\(names), \(day)"
    }

    var body: some View {
        Button(action: open) {
            ZStack {
                if draft {
                    side(tone: .shade)
                    Rectangle().strokeBorder(.ink, lineWidth: 2)
                } else {
                    side(tone: .shade).background(.ground)
                    if heard > 0 {
                        side(tone: .shade).background(.ground).turnedOver()
                            .clipShape(Wipe(fraction: heard)).accessibilityHidden(true)
                    }
                }
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open " + episode.draft.title).accessibilityValue(info)
        .help(summary)
        .overlay(alignment: .bottomTrailing) { if offersActions { menu } }
        .scaleEffect(hovering && !reduced ? 1.012 : 1)
        .animation(reduced ? nil : .easeOut(duration: 0.16), value: hovering)
        .onHover { hovering = $0 }
        .zIndex(hovering ? 1 : 0)
    }

    private var names: String {
        episode.options.solo ? episode.options.hostA : episode.options.hostA + " & " + episode.options.hostB
    }

    private var info: String {
        let time = draft ? "Draft, " + TimeSheet.label(episode.options.seconds) + " " + TimeSheet.unit(episode.options.seconds)
            : heard > 0.01 && heard < 0.99 ? stamp(episode.duration * (1 - heard)) + " left" : stamp(episode.duration)
        return time + (episode.follows.map { ", part \($0.part)" } ?? "") + (editions > 1 ? ", \(editions) editions" : "")
    }

    private var menu: some View {
        Menu(content: actions) {
            Image(systemName: "ellipsis").font(.system(size: 14, weight: .bold)).foregroundStyle(.ink)
                .frame(width: 28, height: 22).background(.ground, in: RoundedRectangle(cornerRadius: 3))
                .contentShape(Rectangle())
        }.inkMenu().padding(stop >= 20 ? 16 : 10).accessibilityLabel("Actions for " + episode.draft.title)
    }

    private func side(tone: SheetStyle) -> some View {
        let wide = stop == 40 ? 4 : stop == 5 ? 1 : 2, tall = stop >= 20 ? 2 : 1
        let w = cell * CGFloat(wide), h = cell * Fold.ratio * CGFloat(tall)
        let pad: CGFloat = stop >= 20 ? 20 : 13
        let type: (size: CGFloat, width: CGFloat, lines: Int) = stop == 40 ? (0.57, 112, 3) : stop == 20 ? (0.32, 96, 5)
            : stop == 10 ? (0.22, 90, 3) : (0.155, 78, 4)
        let art: (w: CGFloat, h: CGFloat) = stop == 40 ? (0.46, 0.66) : stop == 20 ? (0.88, 0.56) : stop == 10 ? (0.4, 0.56) : (0.8, 0.46)
        return ZStack(alignment: .bottomTrailing) {
            Color.clear
            SheetArt(seed: episode.key, style: tone).frame(width: w * art.w, height: h * art.h)
            VStack(alignment: .leading, spacing: 0) {
                Headline(episode.draft.title, size: max(15, cell * type.size), fitting: w - pad * 2, lines: type.lines,
                         weight: 820, width: type.width)
                Spacer(minLength: 4)
                Text(info).font(.mona(14, 640)).lineLimit(2).multilineTextAlignment(.leading).padding(.trailing, 32)
            }.padding(pad).frame(width: w, height: h, alignment: .topLeading)
        }.frame(width: w, height: h)
    }
}
