import SwiftUI

struct DisplayCurrencyMenu: View {
    @Bindable var store: TelemetryStore
    var compact = false

    var body: some View {
        Menu {
            ForEach(CurrencyDisplayMode.allCases) { mode in
                Button {
                    store.currencyMode = mode
                } label: {
                    if store.currencyMode == mode {
                        Label(title(for: mode), systemImage: "checkmark")
                    } else {
                        Text(title(for: mode))
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(compact ? active : "Currency: \(active)")
                Image(systemName: "chevron.down")
                    .font(.system(size: 8))
            }
            .font(.system(size: 10, weight: .semibold, design: .monospaced))
            .foregroundStyle(TelemetryTheme.textPrimary)
            .padding(.horizontal, compact ? 6 : 9)
            .padding(.vertical, compact ? 3 : 5)
            .background(TelemetryTheme.bgSurface.opacity(0.8),
                        in: RoundedRectangle(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(TelemetryTheme.borderSubtle, lineWidth: 1)
            }
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel("Display currency: \(title(for: store.currencyMode))")
        .help("Choose the default currency for displayed costs. Your choice is saved.")
    }

    private var active: String {
        switch store.currencyMode {
        case .usdOnly: "USD"
        case .hkdOnly: "HKD"
        case .splitNative: "Split"
        }
    }

    private func title(for mode: CurrencyDisplayMode) -> String {
        switch mode {
        case .usdOnly: "US Dollar (USD)"
        case .hkdOnly: "Hong Kong Dollar (HKD)"
        case .splitNative: "Split (Codex in USD, others in HKD)"
        }
    }
}
