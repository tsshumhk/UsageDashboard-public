import SwiftUI

struct DisplayCurrencyMenu: View {
    @Bindable var store: TelemetryStore
    var compact = false

    private var active: String {
        let chosen = store.displayCurrency.rawValue
        return store.effectiveCurrency == store.displayCurrency ? chosen : "\(chosen) → USD"
    }

    var body: some View {
        Menu {
            if let suggested = CurrencyCode.suggested(), suggested != .usd {
                Button("System suggestion: \(suggested.menuTitle)") { store.selectCurrency(suggested) }
                Divider()
            }
            ForEach(CurrencyCode.allCases) { code in
                Button {
                    store.selectCurrency(code)
                } label: {
                    if store.displayCurrency == code {
                        Label(code.menuTitle, systemImage: "checkmark")
                    } else {
                        Text(code.menuTitle)
                    }
                }
            }
            if store.displayCurrency != .usd {
                Divider()
                Text(store.currencyStatus)
                Button("Refresh exchange rate") { store.refreshDisplayCurrency() }
                    .disabled(store.currencyLoading)
            }
        } label: {
            Text(compact ? active : "Currency: \(active)")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(TelemetryTheme.textPrimary)
                .padding(.horizontal, compact ? 5 : 8)
                .padding(.vertical, compact ? 3 : 5)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel("Display currency: \(active). \(store.currencyStatus)")
        .help(store.currencyStatus)
    }
}
