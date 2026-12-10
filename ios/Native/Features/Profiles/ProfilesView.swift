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
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @FocusState private var nameFocused: Bool
    @State private var confirmDelete = false
    @State private var pinOffset: CGFloat = 0

    private var state: ProfilesModel.Snapshot { model.snapshot }

    private var backdrop: some View {
        let palette = state.mode == SB_PROFILE_EDIT ? state.palette
            : state.mode == SB_PROFILE_PIN ? state.pinColor : state.tiles.first(where: \.active)?.palette ?? state.palette
        let color = Color(uiColor: NativeStyle.color(sb_profiles_palette(palette)))
        return GeometryReader { geometry in
            let width = geometry.size.width
            ZStack {
                Color(uiColor: NativeStyle.color(0x0c0a12))
                RadialGradient(colors: [color.opacity(0.30), color.opacity(0)], center: UnitPoint(x: 0.25, y: 0.22),
                               startRadius: 0, endRadius: width * 0.95)
                RadialGradient(colors: [color.opacity(0.18), color.opacity(0)], center: UnitPoint(x: 0.85, y: 0.82),
                               startRadius: 0, endRadius: width * 0.8)
            }
        }
        .ignoresSafeArea()
        .animation(reduceMotion ? nil : .easeOut(duration: 0.30), value: palette)
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let unit = ReferenceAppearance.pointsPerUnit(width: width)
            let regular = width >= 700 && horizontalSizeClass == .regular
            ZStack {
                backdrop
                if state.mode == SB_PROFILE_PICK {
                    picker(in: geometry.size, unit: unit, regular: regular)
                } else {
                    let cardWidth = (state.mode == SB_PROFILE_PIN ? 610 : 860) * unit
                    VStack(spacing: 0) {
                        toolbar(unit: unit)
                        ScrollView {
                            if state.mode == SB_PROFILE_PIN {
                                passcode(unit: unit)
                            } else {
                                editor(unit: unit, columns: verticalSizeClass == .compact || (regular && width > geometry.size.height) ? 10 : 5)
                            }
                        }
                        .padding(.horizontal, 28 * unit)
                        .padding(.bottom, 18 * unit)
                    }
                    .frame(width: regular ? min(width - 32, cardWidth) : width,
                           height: regular ? min(max(1, geometry.size.height - 26), (state.mode == SB_PROFILE_PIN ? 934 : 1200) * unit) : geometry.size.height)
                    .background {
                        if regular { ReferenceSheetBackground(radius: 44 * unit) }
                    }
                }
            }
            .foregroundStyle(Color(uiColor: ReferenceAppearance.text))
            .tint(Color(uiColor: NativeStyle.color(sb_library_accent())))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    private func toolbar(unit: CGFloat) -> some View {
        HStack {
            if state.canGoBack {
                control(state.mode == SB_PROFILE_PICK ? "ph_x" : "ph_back", fallback: "chevron.backward",
                        title: state.mode == SB_PROFILE_PICK ? "Close" : "Back", unit: unit, action: back)
            }
            Spacer(minLength: 0)
            if state.mode == SB_PROFILE_EDIT && !state.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                control("ph_check", fallback: "checkmark", title: "Done", unit: unit) { model.action(SB_PROFILE_SAVE) }
            }
        }
        .frame(minHeight: max(48, 90 * unit))
        .padding(.horizontal, 28 * unit)
    }

    private func picker(in size: CGSize, unit: CGFloat, regular: Bool) -> some View {
        let total = state.tiles.count + (state.canAdd ? 1 : 0)
        let landscape = size.width > size.height
        let gap = 28 * unit
        let proposed = min(250 * unit, (size.width - 8 * gap - CGFloat(max(0, total - 1)) * gap) / CGFloat(max(total, 1)) - 40 * unit)
        let singleRow = regular && proposed >= 120 * unit
        let columns = singleRow ? max(1, total) : landscape ? max(1, min(5, total)) : 2
        let available = max(1, (size.width - CGFloat(columns + 1) * gap) / CGFloat(columns))
        let diameter = singleRow ? proposed : min((landscape ? 190 : 220) * unit, available * (landscape ? 0.82 : 0.74))
        let tileWidth = singleRow ? diameter + 40 * unit : landscape ? min(available, diameter + 70 * unit) : available
        let rows = Array(stride(from: 0, to: total, by: columns))
        let rowHeight = diameter + 110 * unit
        let start = singleRow ? max(48, (size.height - diameter) / 2 - 150 * unit)
            : max(72 * unit, size.height * (landscape ? 0.13 : 0.09))
        return ScrollView {
            VStack(spacing: 0) {
                Text(panelText("Who's watching?"))
                    .font(Font(ReferenceAppearance.font((regular ? 56 : 46) * unit, weight: 800, textStyle: .largeTitle)))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, gap)
                    .padding(.bottom, (singleRow ? 78 : 47) * unit)
                ForEach(rows, id: \.self) { start in
                    HStack(alignment: .top, spacing: gap) {
                        ForEach(start..<min(total, start + columns), id: \.self) { index in
                            if state.tiles.indices.contains(index) {
                                tile(state.tiles[index], diameter: diameter, width: tileWidth, unit: unit, size: singleRow ? 29 : 25)
                            } else {
                                addTile(diameter: diameter, width: tileWidth, unit: unit, size: singleRow ? 29 : 25)
                            }
                        }
                    }
                    .frame(minHeight: rowHeight, alignment: .top)
                }
                if state.switching { ProgressView().accessibilityLabel(panelText("Loading…")) }
            }
            .padding(.top, start)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity)
        }
        .overlay(alignment: .top) {
            if state.canGoBack { toolbar(unit: unit) }
        }
    }

    private func tile(_ profile: ProfileTile, diameter: CGFloat, width: CGFloat, unit: CGFloat, size: CGFloat) -> some View {
        Button { model.action(SB_PROFILE_CHOOSE, id: profile.id) } label: {
            VStack(spacing: 18 * unit) {
                avatar(profile.seed, profile.palette, size: diameter, selected: profile.active)
                HStack(spacing: 6 * unit) {
                    Text(profile.name).lineLimit(2).multilineTextAlignment(.center)
                    if profile.locked { glyph("pf_lock", fallback: "lock.fill", size: 26 * unit).accessibilityHidden(true) }
                }
                .font(Font(ReferenceAppearance.font(size * unit, weight: 700, textStyle: .headline)))
            }
            .frame(width: width)
            .contentShape(Rectangle())
        }
        .buttonStyle(ProfilePressStyle())
        .accessibilityAddTraits(profile.active ? .isSelected : [])
        .onLongPressGesture(minimumDuration: 0.5) { model.action(SB_PROFILE_MANAGE, id: profile.id) }
        .accessibilityAction(named: Text(panelText("Edit"))) { model.action(SB_PROFILE_MANAGE, id: profile.id) }
    }

    private func addTile(diameter: CGFloat, width: CGFloat, unit: CGFloat, size: CGFloat) -> some View {
        Button { model.action(SB_PROFILE_ADD) } label: {
            VStack(spacing: 18 * unit) {
                Circle().strokeBorder(.white.opacity(0.27), lineWidth: 3 * unit)
                    .frame(width: diameter * 0.84, height: diameter * 0.84)
                    .overlay { glyph("ph_plus", fallback: "plus", size: min(60 * unit, diameter * 0.55)) }
                    .frame(width: diameter, height: diameter)
                Text(panelText("Add"))
                    .font(Font(ReferenceAppearance.font(size * unit, weight: 700, textStyle: .headline)))
                    .foregroundStyle(.white.opacity(0.76))
            }
            .frame(width: width)
            .contentShape(Rectangle())
        }
        .buttonStyle(ProfilePressStyle())
    }

    private func passcode(unit: CGFloat) -> some View {
        VStack(spacing: 0) {
            avatar(state.pinSeed, state.pinColor, size: 170 * unit)
                .padding(.top, 40 * unit)
            Text(state.pinName)
                .font(Font(ReferenceAppearance.font(32 * unit, weight: 800, textStyle: .title2)))
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 20 * unit)
            HStack(spacing: 26 * unit) {
                ForEach(0..<4) { index in
                    Circle()
                        .fill(index < state.digits ? .white : .clear)
                        .overlay(Circle().strokeBorder(.white.opacity(0.47), lineWidth: max(1, 2.5 * unit)))
                        .frame(width: 22 * unit, height: 22 * unit)
                }
            }
            .padding(.top, 32 * unit)
            .accessibilityLabel("\(state.digits.formatted()) / 4")
            .offset(x: pinOffset)
            .onChange(of: state.failures) { _ in
                if !reduceMotion {
                    pinOffset = 8
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.25)) { pinOffset = 0 }
                }
            }
            Text(state.seconds > 0 ? state.seconds.formatted() : " ")
                .font(Font(ReferenceAppearance.font(25 * unit, weight: 700, textStyle: .subheadline)).monospacedDigit())
                .padding(.vertical, 15 * unit)
                .accessibilityHidden(state.seconds == 0)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20 * unit), count: 3), spacing: 12 * unit) {
                ForEach([1, 2, 3, 4, 5, 6, 7, 8, 9, -1, 0, 10], id: \.self) { digit in
                    if digit == -1 { Color.clear.accessibilityHidden(true) }
                    else {
                        Button { model.action(SB_PROFILE_DIGIT, value: Int32(digit)) } label: {
                            Group {
                                if digit == 10 { glyph("backspace", fallback: "delete.backward", size: 36 * unit) }
                                else { Text(digit.formatted()).font(Font(ReferenceAppearance.font(32 * unit, weight: 600, textStyle: .title2))) }
                            }
                            .frame(maxWidth: .infinity, minHeight: max(44, 92 * unit))
                            .background(.white.opacity(0.055), in: Capsule())
                        }
                        .buttonStyle(ProfilePressStyle())
                        .disabled(state.seconds > 0)
                        .opacity(state.seconds > 0 ? 0.35 : 1)
                        .accessibilityLabel(digit == 10 ? panelText("Backspace") : digit.formatted())
                    }
                }
            }
            .frame(maxWidth: 490 * unit)
            .environment(\.layoutDirection, .leftToRight)
        }
        .frame(maxWidth: .infinity)
    }

    private func editor(unit: CGFloat, columns: Int) -> some View {
        VStack(alignment: .leading, spacing: 18 * unit) {
            avatar(state.seed, state.palette, size: 200 * unit)
                .frame(maxWidth: .infinity)
                .padding(.top, 30 * unit)
                .padding(.bottom, 18 * unit)
            TextField(panelString(sb_profiles_editor_name_label()),
                      text: Binding(get: { state.name }, set: model.name))
                .textFieldStyle(.plain)
                .textContentType(.nickname)
                .font(Font(ReferenceAppearance.font(32 * unit, weight: 700, textStyle: .title3)))
                .padding(.horizontal, 34 * unit)
                .frame(maxWidth: 560 * unit, minHeight: max(44, 92 * unit))
                .background(.white.opacity(nameFocused ? 0.12 : 0.065), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.accentColor.opacity(nameFocused ? 1 : 0), lineWidth: 1.5))
                .frame(maxWidth: .infinity)
                .submitLabel(.done)
                .focused($nameFocused)
                .onSubmit { model.action(SB_PROFILE_NAME_DONE) }
                .onAppear { if state.isNew { nameFocused = true } }

            sectionTitle("Face", unit: unit).padding(.top, 24 * unit)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 18 * unit) {
                    ForEach(0..<Int(sb_profiles_face_count()), id: \.self) { index in
                        let selected = Int(state.seed % UInt32(sb_profiles_face_count())) == index
                        Button { model.action(SB_PROFILE_FACE, value: Int32(index)) } label: {
                            avatar(UInt32(index), state.palette, size: 112 * unit, selected: selected)
                        }
                        .buttonStyle(ProfilePressStyle())
                        .accessibilityLabel(panelText(avatarNames[index]))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 4)
            }

            sectionTitle("Colour", unit: unit).padding(.top, 15 * unit)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8 * unit), count: columns), spacing: 22 * unit) {
                ForEach(0..<sb_profiles_palette_count(), id: \.self) { index in
                    let selected = state.palette == index
                    Button { model.action(SB_PROFILE_COLOR, value: index) } label: {
                        Circle()
                            .fill(Color(uiColor: NativeStyle.color(sb_profiles_palette(index))))
                            .overlay {
                                if selected {
                                    Circle().strokeBorder(.white, lineWidth: 2)
                                    glyph("ph_check", fallback: "checkmark", size: 36 * unit).foregroundStyle(.black.opacity(0.68))
                                }
                            }
                            .aspectRatio(1, contentMode: .fit)
                            .frame(maxWidth: (columns == 10 ? 72 : 96) * unit)
                    }
                    .buttonStyle(ProfilePressStyle())
                    .accessibilityLabel("\(panelText("Colour")) \((Int(index) + 1).formatted())")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            if !state.isNew {
                Toggle(isOn: Binding(get: { state.locked }, set: { _ in model.action(SB_PROFILE_LOCK) })) {
                    HStack(spacing: 12) {
                        glyph(state.locked ? "pf_lock" : "pf_unlock", fallback: "lock", size: 44 * unit)
                        Text(panelText("Lock")).font(Font(ReferenceAppearance.font(25 * unit, weight: 600, textStyle: .body)))
                    }
                }
                .padding(.horizontal, 26 * unit)
                .frame(minHeight: max(48, 96 * unit))
                .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 28 * unit))
                if state.canDelete {
                    HStack(spacing: 10) {
                        glyph("pf_delete", fallback: "trash", size: 34 * unit)
                        Text(panelText("Delete"))
                    }
                    .font(Font(ReferenceAppearance.font(25 * unit, weight: 700, textStyle: .headline)))
                    .foregroundStyle(Color(uiColor: NativeStyle.color(0xf59a9a)))
                    .frame(maxWidth: 420 * unit, minHeight: max(44, 84 * unit))
                    .background(Color.red.opacity(0.18), in: Capsule())
                    .contentShape(Capsule())
                    .frame(maxWidth: .infinity)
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

    private func glyph(_ icon: String, fallback: String, size: CGFloat) -> some View {
        Group {
            if let image = ReferenceAppearance.icon(icon, size: size, mirrored: icon == "ph_back") {
                Image(uiImage: image)
            } else {
                Image(systemName: fallback).font(.system(size: size * 0.75, weight: .semibold))
            }
        }
    }

    private func control(_ icon: String, fallback: String, title: String, unit: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            glyph(icon, fallback: fallback, size: 36 * unit)
                .frame(width: max(44, 80 * unit), height: max(44, 80 * unit))
                .background(.white.opacity(0.085), in: Circle())
        }
        .buttonStyle(ProfilePressStyle())
        .accessibilityLabel(panelText(title))
    }

    private func sectionTitle(_ title: String, unit: CGFloat) -> some View {
        Text(panelText(title))
            .font(Font(ReferenceAppearance.font(21 * unit, weight: 800, textStyle: .footnote)))
            .foregroundStyle(.white.opacity(0.54))
            .accessibilityAddTraits(.isHeader)
    }

    private func back() {
        guard state.canGoBack else { return }
        nameFocused = false
        model.action(SB_PROFILE_BACK)
    }

    private let avatarNames = ["Cat", "Dog", "Bear", "Rabbit", "Fox", "Panda", "Frog", "Owl", "Penguin", "Mouse", "Pig", "Koala", "Chick", "Monster", "Alien", "Robot"]

    private func avatar(_ seed: UInt32, _ palette: Int32, size: CGFloat, selected: Bool = false) -> some View {
        ReferenceProfileFace(avatar: ReferenceAvatar(seed: seed, palette: palette), size: size, selected: selected)
    }

}

private struct ProfilePressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.95 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

@MainActor @_cdecl("sb_native_profiles_create")
func createProfiles() -> UnsafeMutableRawPointer {
    let model = ProfilesModel()
    model.refresh()
    let controller = UIHostingController(rootView: ProfilesView(model: model))
    controller.view.backgroundColor = NativeStyle.color(0x0c0a12)
    controller.view.accessibilityViewIsModal = true
    return Unmanaged.passRetained(controller).toOpaque()
}
