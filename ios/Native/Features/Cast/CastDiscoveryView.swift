import SwiftUI
import UIKit

@MainActor
struct CastDiscoveryView: View {
    @ObservedObject var model: CastSheetModel
    let unit: CGFloat
    private var state: CastSheetModel.Discovery { model.discovery }
    private var accent: Color { Color(uiColor: NativeStyle.color(sb_panel_accent())) }

    var body: some View {
        VStack(spacing: 4) {
            ScrollView {
                VStack(spacing: 10 * unit) {
                    if state.mode < 0 { devices }
                    else { keypad }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 22 * unit)
                .padding(.top, 6)
            }
            if state.mode < 0 {
                Button(panelText("Add a TV by its address")) { model.action(SB_CAST_ADD_ADDRESS) }
                    .font(ReferenceAppearance.swiftFont(22 * unit, weight: 600, textStyle: .subheadline))
                    .foregroundStyle(.white.opacity(0.62))
                    .frame(minHeight: 44)
                    .buttonStyle(.plain)
                    .padding(.bottom, 4)
            }
        }
    }

    @ViewBuilder private var devices: some View {
        if state.rows.isEmpty {
            castIcon("ph_tv", fallback: "tv", size: 64 * unit)
                .foregroundStyle(.white.opacity(state.scanning ? 0.48 : 0.25))
                .frame(maxWidth: .infinity, minHeight: 152 * unit)
        }
        ForEach(state.rows, id: \.argument) { device in
            let connected = device.has(Int32(SB_PANEL_SELECTED))
            let busy = device.has(Int32(SB_PANEL_DISABLED))
            let style = RoundedRectangle(cornerRadius: 26 * unit, style: .continuous)
            HStack(spacing: 7) {
                Button { model.action(SB_CAST_DEVICE, device.argument) } label: {
                    HStack(spacing: 9) {
                        castIcon(connected ? "ph_cast_on" : "ph_tv", fallback: "tv", size: 28 * unit)
                            .foregroundStyle(connected ? Color(uiColor: ReferenceAppearance.page) : .white)
                            .frame(width: 52 * unit, height: 52 * unit)
                            .background(.white.opacity(connected ? 0.92 : 0.075), in: Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text(device.title).font(ReferenceAppearance.swiftFont(26 * unit, weight: 700, textStyle: .headline))
                            if !device.detail.isEmpty {
                                Text(device.detail)
                                    .font(ReferenceAppearance.swiftFont(19 * unit, weight: 600, textStyle: .caption1))
                                    .foregroundStyle(.white.opacity(0.51))
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .foregroundStyle(.white)
                    .frame(minHeight: max(44, 92 * unit))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(busy)
                if busy { ProgressView().accessibilityLabel(panelText("Loading…")) }
                else if device.color != 0 {
                    Circle().fill(Color(uiColor: NativeStyle.color(device.color)))
                        .frame(width: 6, height: 6).accessibilityHidden(true)
                }
                if connected {
                    Button(panelText("Disconnect")) { model.action(SB_CAST_DISCONNECT) }
                        .font(ReferenceAppearance.swiftFont(20 * unit, weight: 700, textStyle: .caption1))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(.white.opacity(0.07), in: Capsule())
                        .frame(minHeight: 44)
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12 * unit)
            .background(.white.opacity(connected ? 0.095 : 0.04), in: style)
            .overlay { style.strokeBorder(.white.opacity(connected ? 0.23 : 0.07), lineWidth: 0.75).allowsHitTesting(false) }
        }
    }

    private var keypad: some View {
        let address = state.mode == SB_CAST_PAD_IP
        let hex = state.mode == SB_CAST_PAD_HEX
        let pin = state.mode == SB_CAST_PAD_PIN
        let digits: [Int?] = hex ? [1, 2, 3, 10, 4, 5, 6, 11, 7, 8, 9, 12, 13, 0, 14, 15, nil, nil, nil, -1] :
            [1, 2, 3, 4, 5, 6, 7, 8, 9, address ? -4 : nil, 0, -1]
        return VStack(spacing: 10 * unit) {
            Text(panelText(address ? "The TV’s address" : pin ? "Enter the PIN shown on the TV" : "Enter the code shown on the TV"))
                .font(ReferenceAppearance.swiftFont(28 * unit, weight: 700, textStyle: .headline))
                .multilineTextAlignment(.center)
            if address {
                Text(panelText("On the TV: Settings, Network, Wi-Fi, Advanced")).foregroundStyle(.secondary)
                    .font(.footnote).multilineTextAlignment(.center)
            }
            if state.locked || (state.wrong > 0 && state.code.isEmpty) {
                Text(panelText(state.locked ? "Too many tries: wait a minute, then refresh" : "Wrong code, try again"))
                    .font(.footnote).foregroundStyle(Color(uiColor: NativeStyle.color(0xef8f8a)))
                    .multilineTextAlignment(.center)
            }
            codeField(single: address || pin, count: hex ? 6 : 4)
                .padding(.vertical, 4)
                .environment(\.layoutDirection, .leftToRight)
            ProgressView()
                .opacity(state.sent ? 1 : 0).accessibilityHidden(!state.sent)
                .frame(height: 48 * unit)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14 * unit), count: hex ? 4 : 3),
                      spacing: 14 * unit) {
                ForEach(digits.indices, id: \.self) { index in
                    if let digit = digits[index] { digitButton(digit) }
                    else { Color.clear.frame(height: max(44, 86 * unit)).accessibilityHidden(true) }
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            .disabled(state.locked || state.sent)
            if address || pin {
                HStack {
                    if address { keypadAction("Cancel", selected: false) { model.action(SB_CAST_CANCEL_ADDRESS) } }
                    keypadAction(address ? "Add" : "OK", selected: true) { model.action(SB_CAST_DIGIT, -3) }
                        .disabled(state.code.isEmpty)
                }
                .padding(.top, 6)
            }
        }
        .padding(.bottom, 14)
        .frame(maxWidth: 390)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func codeField(single: Bool, count: Int) -> some View {
        if single {
            let shape = RoundedRectangle(cornerRadius: 26 * unit)
            Text(state.code.isEmpty ? " " : state.code)
                .font(ReferenceAppearance.swiftFont(46 * unit, weight: 800, textStyle: .title2).monospacedDigit())
                .frame(maxWidth: .infinity, minHeight: 108 * unit)
                .background(.white.opacity(0.05), in: shape)
                .overlay { shape.strokeBorder(accent.opacity(0.7), lineWidth: 1) }
        } else {
            let characters = Array(state.code)
            HStack(spacing: (count == 4 ? 18 : 12) * unit) {
                ForEach(0..<count, id: \.self) { index in
                    let filled = index < characters.count
                    let focused = index <= characters.count
                    let shape = RoundedRectangle(cornerRadius: 20 * unit)
                    Text(filled ? String(characters[index]) : " ")
                        .font(ReferenceAppearance.swiftFont(46 * unit, weight: 800, textStyle: .title2).monospacedDigit())
                        .frame(maxWidth: 92 * unit, minHeight: 108 * unit)
                        .background(.white.opacity(filled ? 0.09 : 0.04), in: shape)
                        .overlay { shape.strokeBorder(focused ? accent.opacity(0.8) : .white.opacity(0.1),
                                                      lineWidth: focused ? 1.5 : 0.75) }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(state.code)
        }
    }

    private func digitButton(_ digit: Int) -> some View {
        let text = digit == -1 ? panelText("Backspace") : digit == -4 ? "." : String(digit, radix: 16, uppercase: true)
        return Button { model.action(SB_CAST_DIGIT, Int32(digit)) } label: {
            Group {
                if digit == -1 { castIcon("ph_back", fallback: "delete.backward", size: 44 * unit) }
                else { Text(text).font(ReferenceAppearance.swiftFont(38 * unit, weight: 700, textStyle: .title2)) }
            }
            .frame(maxWidth: .infinity, minHeight: max(44, 86 * unit))
            .background(.white.opacity(0.055), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text)
    }

    private func keypadAction(_ name: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(panelText(name))
                .font(ReferenceAppearance.swiftFont(25 * unit, weight: 700, textStyle: .headline))
                .foregroundStyle(selected ? .black : .white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(.white.opacity(selected ? 0.92 : 0.07), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
