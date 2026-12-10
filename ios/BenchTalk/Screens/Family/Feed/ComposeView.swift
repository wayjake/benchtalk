import PhotosUI
import SwiftUI

/// New post (feed.post): a caption, up to ten photos and videos that upload as
/// they're picked, and Post, as the web's composer. Opened from the Feed tab.
struct ComposeView: View {
    let teams: [ComposeModel.Team]
    /// The new post, for the feed to put on top
    let posted: (FeedPost) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var model: ComposeModel?
    @State private var picked: [PhotosPickerItem] = []
    @State private var confirmingDiscard = false
    @State private var askingTerms = false
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            Group {
                if let model { form(model) } else { ProgressView() }
            }
            .background(ScreenGround())
            .navigationTitle("New post")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if model?.hasWork == true { confirmingDiscard = true } else { dismiss() }
                    }
                    .disabled(model?.posting == true)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if let model { postButton(model) }
                }
            }
        }
        .interactiveDismissDisabled(model?.hasWork == true)
        .task {
            if model == nil { model = ComposeModel(app: app, teams: teams) }
        }
        .confirmationDialog("Discard this post?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive) {
                model?.discardAll()
                dismiss()
            }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text("The photos and videos you added won't be posted.")
        }
        .sheet(isPresented: $askingTerms) {
            TermsSheet { agreed in
                askingTerms = false
                if agreed { Task { await post() } }
            }
        }
    }

    private func postButton(_ model: ComposeModel) -> some View {
        Button {
            typing = false
            if app.needsTerms { askingTerms = true } else { Task { await post() } }
        } label: {
            if model.posting {
                if model.anyUploading {
                    Text("\(Int((model.progress * 100).rounded()))%").monospacedDigit()
                } else {
                    ProgressView()
                }
            } else {
                Text("Post").bold()
            }
        }
        .disabled(!model.canPost)
        .accessibilityIdentifier("publishPost")
        .accessibilityHint(model.items.isEmpty ? "Add a photo or video to post" : "")
    }

    private func post() async {
        guard let model, let post = await model.post() else { return }
        posted(post)
        dismiss()
    }

    private func form(_ model: ComposeModel) -> some View {
        @Bindable var model = model
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if model.teams.count > 1 {
                    Card {
                        Picker("Team", selection: $model.teamId) {
                            ForEach(model.teams) { team in Text(team.name).tag(team.id) }
                        }
                        .pickerStyle(.menu)
                        .tint(Palette.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        // Files upload to one team's drafts: pick the team first
                        .disabled(!model.items.isEmpty)
                    }
                }

                Card {
                    VStack(alignment: .trailing, spacing: 4) {
                        TextField("Share a photo or video with the team", text: $model.caption, axis: .vertical)
                            .font(.btBody)
                            .lineLimit(3...8)
                            .focused($typing)
                            .accessibilityIdentifier("caption")
                        if model.caption.count > ComposeModel.maxCaption - 100 {
                            Text("\(ComposeModel.maxCaption - model.caption.count) left")
                                .font(.btCaption)
                                .foregroundStyle(Palette.muted)
                        }
                    }
                    .padding(14)
                }

                media(model)

                if model.posting && model.anyUploading {
                    Text("Finishing upload. Keep BenchTalk open until it's posted.")
                        .font(.btSmall)
                        .foregroundStyle(Palette.muted)
                }
                if let error = model.error {
                    Text(error)
                        .font(.btSmall)
                        .foregroundStyle(Palette.danger)
                        .accessibilityIdentifier("composeError")
                }
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: picked) {
            guard !picked.isEmpty else { return }
            model.add(picked)
            picked = []
        }
    }

    private func media(_ model: ComposeModel) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)], spacing: 8) {
            ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                ComposeTile(item: item, number: index + 1, remove: { model.remove(item.id) }, retry: { model.retry(item.id) })
            }
            if model.room > 0 {
                PhotosPicker(selection: $picked, maxSelectionCount: model.room, matching: .any(of: [.images, .videos]),
                             preferredItemEncoding: .compatible) {
                    VStack(spacing: 6) {
                        Image(systemName: "photo.badge.plus").font(.system(size: 26))
                        Text(model.items.isEmpty ? "Add photos or videos" : "Add more")
                            .font(.btCaption)
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(Palette.primary)
                    .frame(maxWidth: .infinity, minHeight: 100)
                    .aspectRatio(1, contentMode: .fit)
                    .background(Palette.primarySoft, in: .rect(cornerRadius: 12))
                }
                .disabled(model.posting)
                .accessibilityIdentifier("addMedia")
            }
        }
    }
}

/// One picked file: its picture, how its upload is going, and Remove.
private struct ComposeTile: View {
    let item: ComposeModel.Item
    let number: Int
    let remove: () -> Void
    let retry: () -> Void

    private var what: String { item.kind == .video ? "video \(number)" : "photo \(number)" }

    var body: some View {
        ZStack {
            Rectangle().fill(Palette.surface2)
            if let preview = item.preview, let image = UIImage(contentsOfFile: preview.path) {
                Image(uiImage: image).resizable().scaledToFill()
            }
            overlay
        }
        .frame(minWidth: 100, minHeight: 100)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 12))
        .overlay(alignment: .bottomLeading) {
            if item.kind == .video {
                Image(systemName: "video.fill")
                    .font(.caption)
                    .foregroundStyle(.white)
                    .padding(6)
                    .background(.black.opacity(0.55), in: .circle)
                    .padding(6)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button(action: remove) {
                Image(systemName: "xmark")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(.black.opacity(0.6), in: .circle)
                    .padding(9)
                    .contentShape(.rect)
            }
            .accessibilityLabel("Remove \(what)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(what.prefix(1).uppercased() + what.dropFirst())
        .accessibilityValue(status)
        .accessibilityIdentifier("composeItem")
    }

    private var status: String {
        switch item.state {
        case .preparing: "Getting ready"
        case .uploading(let share): "Uploading, \(Int((share * 100).rounded())) percent"
        case .uploaded: "Uploaded"
        case .failed(let message): "Didn't upload. \(message)"
        }
    }

    @ViewBuilder private var overlay: some View {
        switch item.state {
        case .preparing:
            ProgressView()
        case .uploading(let share):
            ZStack(alignment: .bottom) {
                Color.black.opacity(0.25)
                ProgressView(value: share)
                    .tint(.white)
                    .padding(10)
            }
        case .uploaded:
            EmptyView()
        case .failed:
            ZStack {
                Color.black.opacity(0.55)
                if item.prepared == nil {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.white).accessibilityHidden(true)
                } else {
                    Button("Retry", action: retry)
                    .font(.btCaption.bold())
                    .foregroundStyle(.white)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("Retry \(what)")
                }
            }
        }
    }
}
