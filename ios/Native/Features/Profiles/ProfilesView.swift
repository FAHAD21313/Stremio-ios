import SwiftUI
import UIKit

private struct ProfileTile: Identifiable, Equatable {
    let id: String
    let name: String
    let seed: UInt32
    let palette: Int32
    let active: Bool
    let locked: Bool
}

private final class ProfileTiles {
    var values: [ProfileTile] = []

    static let emit: SBProfileEmit = { context, source in
        guard let context, let tile = source?.pointee else { return }
        let rows = Unmanaged<ProfileTiles>.fromOpaque(context).takeUnretainedValue()
        rows.values.append(ProfileTile(id: panelString(tile.id), name: panelString(tile.name), seed: tile.seed,
                                       palette: tile.palette, active: tile.active != 0, locked: tile.locked != 0))
    }
}

@MainActor
private final class ProfilesModel: ObservableObject {
    struct Snapshot: Equatable {
        var mode = SB_PROFILE_PICK
        var canGoBack = false
        var closing = false
        var switching = false
        var canAdd = false
        var tiles: [ProfileTile] = []
        var name = ""
        var seed: UInt32 = 0
        var palette: Int32 = 0
        var isNew = false
        var locked = false
        var canDelete = false
        var pinName = ""
        var pinSeed: UInt32 = 0
        var pinColor: Int32 = 0
        var failures: UInt32 = 0
        var digits = 0
        var seconds = 0
    }

    @Published private(set) var snapshot = Snapshot()
    private let session = sb_profiles_editor_session()

    func refresh() {
        guard sb_profiles_editor_active() != 0 && sb_profiles_editor_session() == session else { return }
        let state = sb_profiles_editor_state(session)
        let profiles = ProfileTiles()
        sb_profiles_editor_tiles(session, ProfileTiles.emit, Unmanaged.passUnretained(profiles).toOpaque())
        let next = Snapshot(mode: Int(state.mode), canGoBack: state.returning != 0, closing: state.closing != 0,
                            switching: state.switching != 0, canAdd: state.can_add != 0, tiles: profiles.values,
                            name: panelString(state.name), seed: state.seed, palette: state.palette,
                            isNew: state.is_new != 0, locked: state.locked != 0, canDelete: state.can_delete != 0,
                            pinName: panelString(state.pin_name), pinSeed: state.pin_seed, pinColor: state.pin_col,
                            failures: state.failures, digits: Int(state.digits), seconds: Int(state.seconds))
        if snapshot != next { snapshot = next }
    }

    func name(_ value: String) {
        sb_profiles_editor_name(session, value)
        refresh()
    }

    func action(_ action: Int, value: Int32 = 0, id: String = "") {
        sb_profiles_editor_action(session, Int32(action), value, id)
        refresh()
    }
}

@MainActor
private struct ProfilesView: View {
    @ObservedObject var model: ProfilesModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var nameFocused: Bool
    @State private var confirmDelete = false
    @State private var pinOffset: CGFloat = 0

    private var state: ProfilesModel.Snapshot { model.snapshot }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if state.canGoBack {
                    Button { back() } label: {
                        Image(systemName: "chevron.backward").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(panelText("Back"))
                }
                Spacer()
                if state.mode == SB_PROFILE_EDIT {
                    Button(panelText("Done")) { model.action(SB_PROFILE_SAVE) }
                        .font(.headline)
                        .disabled(state.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .frame(minHeight: 48)
            .padding(.horizontal, 12)
            ScrollView {
                Group {
                    switch state.mode {
                    case SB_PROFILE_PIN: passcode
                    case SB_PROFILE_EDIT: editor
                    default: picker
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 20)
                .frame(maxWidth: 740)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .environment(\.layoutDirection, i18n_rtl() != 0 ? .rightToLeft : .leftToRight)
        .disabled(state.switching || state.closing)
        .accessibilityAction(.escape) { back() }
        .task {
            while !Task.isCancelled {
                model.refresh()
                try? await Task.sleep(nanoseconds: 180_000_000)
            }
        }
    }

    private var picker: some View {
        VStack(spacing: 24) {
            Text(panelText("Who's watching?"))
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 125), spacing: 12)], spacing: 20) {
                ForEach(state.tiles) { profile in
                    Button { model.action(SB_PROFILE_CHOOSE, id: profile.id) } label: {
                        VStack(spacing: 8) {
                            avatar(profile.seed, profile.palette, size: 92, selected: profile.active)
                            Label { Text(profile.name) } icon: {
                                if profile.locked { Image(systemName: "lock.fill").font(.caption) }
                            }
                            .font(.headline)
                            .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity, minHeight: 128, alignment: .top)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(profile.active ? .isSelected : [])
                    .onLongPressGesture(minimumDuration: 0.5) { model.action(SB_PROFILE_MANAGE, id: profile.id) }
                    .accessibilityAction(named: Text(panelText("Edit"))) { model.action(SB_PROFILE_MANAGE, id: profile.id) }
                }
                if state.canAdd {
                    Button { model.action(SB_PROFILE_ADD) } label: {
                        VStack(spacing: 8) {
                            Image(systemName: "plus.circle")
                                .font(.system(size: 60, weight: .light))
                                .frame(width: 92, height: 92)
                            Text(panelText("Add")).font(.headline)
                        }
                        .frame(maxWidth: .infinity, minHeight: 128, alignment: .top)
                    }
                    .buttonStyle(.plain)
                }
            }
            if state.switching { ProgressView().accessibilityLabel(panelText("Loading…")) }
        }
        .padding(.top, 20)
    }

    private var passcode: some View {
        VStack(spacing: 16) {
            avatar(state.pinSeed, state.pinColor, size: 82)
            Text(state.pinName).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            HStack(spacing: 12) {
                ForEach(0..<4) { index in
                    Image(systemName: index < state.digits ? "circle.fill" : "circle")
                }
            }
            .font(.body.weight(.medium))
            .accessibilityLabel("\(state.digits.formatted()) / 4")
            .offset(x: pinOffset)
            .onChange(of: state.failures) { _ in
                if !reduceMotion {
                    pinOffset = 8
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.25)) { pinOffset = 0 }
                }
            }
            if state.seconds > 0 { Text(state.seconds.formatted()).font(.subheadline.monospacedDigit()) }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach([1, 2, 3, 4, 5, 6, 7, 8, 9, -1, 0, 10], id: \.self) { digit in
                    if digit == -1 { Color.clear.accessibilityHidden(true) }
                    else {
                        Button { model.action(SB_PROFILE_DIGIT, value: Int32(digit)) } label: {
                            Group {
                                if digit == 10 { Image(systemName: "delete.backward") }
                                else { Text(digit.formatted()).font(.title2) }
                            }
                            .frame(maxWidth: .infinity, minHeight: 45)
                        }
                        .buttonStyle(.bordered)
                        .disabled(state.seconds > 0)
                        .accessibilityLabel(digit == 10 ? panelText("Backspace") : digit.formatted())
                    }
                }
            }
            .frame(maxWidth: 340)
            .environment(\.layoutDirection, .leftToRight)
        }
        .padding(.top, 12)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 18) {
            avatar(state.seed, state.palette, size: 100)
                .frame(maxWidth: .infinity)
            TextField(panelString(sb_profiles_editor_name_label()),
                      text: Binding(get: { state.name }, set: model.name))
                .textFieldStyle(.roundedBorder)
                .textContentType(.nickname)
                .font(.title3)
                .submitLabel(.done)
                .focused($nameFocused)
                .onSubmit { model.action(SB_PROFILE_NAME_DONE) }
                .onAppear { if state.isNew { nameFocused = true } }

            Text(panelText("Face")).font(.headline).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(0..<Int(sb_profiles_face_count()), id: \.self) { index in
                        let selected = Int(state.seed % UInt32(sb_profiles_face_count())) == index
                        Button { model.action(SB_PROFILE_FACE, value: Int32(index)) } label: {
                            avatar(UInt32(index), state.palette, size: 58, selected: selected)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(panelText(avatarNames[index]))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 4)
            }

            Text(panelText("Colour")).font(.headline).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 8)], spacing: 8) {
                ForEach(0..<sb_profiles_palette_count(), id: \.self) { index in
                    let selected = state.palette == index
                    Button { model.action(SB_PROFILE_COLOR, value: index) } label: {
                        Circle()
                            .fill(Color(uiColor: NativeStyle.color(sb_profiles_palette(index))))
                            .frame(width: 38, height: 38)
                            .overlay {
                                if selected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.white, .black.opacity(0.75))
                                }
                            }
                            .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(panelText("Colour")) \((Int(index) + 1).formatted())")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            if !state.isNew {
                Toggle(panelText("Lock"), isOn: Binding(get: { state.locked }, set: { _ in model.action(SB_PROFILE_LOCK) }))
                if state.canDelete {
                    Label(panelText("Delete"), systemImage: "trash")
                        .font(.headline)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color.red.opacity(0.12), in: Capsule())
                        .onLongPressGesture(minimumDuration: 1.4) { model.action(SB_PROFILE_DELETE) }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { confirmDelete = true }
                        .confirmationDialog(panelText("Delete"), isPresented: $confirmDelete, titleVisibility: .visible) {
                            Button(panelText("Delete"), role: .destructive) { model.action(SB_PROFILE_DELETE) }
                        }
                }
            }
        }
    }

    private func back() {
        guard state.canGoBack else { return }
        nameFocused = false
        model.action(SB_PROFILE_BACK)
    }

    private let animals = ["🐱", "🐶", "🐻", "🐰", "🦊", "🐼", "🐸", "🦉", "🐧", "🐭", "🐷", "🐨", "🐤", "👁️", "👽", "🤖"]
    private let avatarNames = ["Cat", "Dog", "Bear", "Rabbit", "Fox", "Panda", "Frog", "Owl", "Penguin", "Mouse", "Pig", "Koala", "Chick", "Monster", "Alien", "Robot"]

    private func avatar(_ seed: UInt32, _ palette: Int32, size: CGFloat, selected: Bool = false) -> some View {
        Text(animals[Int(seed) % animals.count])
            .font(.system(size: size * 0.54))
            .frame(width: size, height: size)
            .background(Color(uiColor: NativeStyle.color(sb_profiles_palette(palette))), in: Circle())
            .overlay(Circle().strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 3))
            .accessibilityHidden(true)
    }
}

@MainActor @_cdecl("sb_native_profiles_create")
func createProfiles() -> UnsafeMutableRawPointer {
    let model = ProfilesModel()
    model.refresh()
    let controller = UIHostingController(rootView: ProfilesView(model: model))
    controller.view.backgroundColor = .systemGroupedBackground
    controller.view.accessibilityViewIsModal = true
    return Unmanaged.passRetained(controller).toOpaque()
}
