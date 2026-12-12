# UsageDashboard

A native macOS menu-bar dashboard for viewing recent AI usage and estimated quotas from Antigravity, Codex, and Gemini CLI. It includes a two-row menu-bar meter, a Mini Mode widget, and a detailed usage window. Balances labeled Codex Live come from the signed-in Codex CLI. Local token estimates and costs are not provider billing records.

## Screenshots

The public edition shows Antigravity Gemini, Antigravity Claude/GPT, OpenAI Codex and Gemini CLI. ChatGPT Dots usage is not supported in this edition because there is no independent quota source available to the app.

![Full dashboard: provider quotas, usage totals, cost by platform, model distribution, and activity](docs/screenshots/dashboard.webp)

<details>
<summary>See the macOS menu-bar meter, popover and Mini Mode</summary>

**Menu-bar meter**

![Menu-bar meter with the supported quota indicators](docs/screenshots/status-meter.png)

**Popover (top and scrolled)**

The public popover scrolls. The first image starts at the top; the second shows the full Gemini CLI card.

<img src="docs/screenshots/menu-bar.png" alt="Top of the public popover, with the Antigravity and Codex quota cards" width="380">
<img src="docs/screenshots/menu-bar-scrolled.png" alt="Lower public popover, including the full Gemini CLI quota card" width="380">

**Mini Mode**

![Mini Mode floating quota display](docs/screenshots/mini-mode.png)

</details>

Previews are from version **1.0.3** and use synthetic data, not real account activity. Interface labels are in English; session titles from local logs keep their original text.

The menu-bar item starts even when macOS restores the app without opening the dashboard. The Mini Mode switch is remembered across launches.

## Build and run

Requires macOS 14 or later and the Swift 6 toolchain (Xcode or Command Line Tools).

```sh
swift build -c release
./Scripts/build_app.sh
```

The packaging script creates `build/UsageDashboard.app` and `build/UsageDashboard.app.zip` locally. Open the app to see the menu-bar item. The upper meter shows the five-hour window and the lower meter shows the seven-day window. Use **DIAG** to pick an alternate log folder or turn on sample preview.

## Privacy

The app reads local tool logs and can derive usage figures and session titles from them. This source distribution contains no real transcripts, API keys, settings, or user data. The parser check uses synthetic fixtures in temporary directories. Do not commit or share your own logs or diagnostics output.

## Verify the parsers

```sh
swiftc -swift-version 6 -parse-as-library \
  Sources/UsageDashboard/Models/TelemetryModels.swift \
  Sources/UsageDashboard/Services/LogParsers.swift \
  Scripts/verify_parsers.swift -o /tmp/verify-usage-dashboard
/tmp/verify-usage-dashboard
```

## Quota sources

- The menu-bar and Mini Mode retain their existing local estimates and layout. The popover labels those estimates and shows when the logs were last checked.
- In the popover, **Check Antigravity Quota** runs Google's official [`agy usage --json`](https://antigravity.google/docs/cli/commands/usage/) on demand (CLI 1.5.22 or later, already signed in with the relevant Google account). The app does not install the CLI or sign in. It does not query Google automatically. Gemini and Claude/GPT 5-hour and weekly windows are shown only when returned by the CLI. A reading is stale after 15 minutes or when its reported reset passes.
- With a supported signed-in Codex CLI and the default Codex log directory, the dashboard reads the official 5-hour and 7-day account windows through the local `codex app-server` on launch and approximately every two minutes while Auto Refresh is on. No prompt is submitted. A live value expires after three minutes or at its next reset, whichever comes first. If Codex is unavailable, unsigned in, or a custom log directory is selected, the dashboard shows local estimates instead. Token counts always describe local logs, not the account quota. Gemini CLI remains estimate-only.
- Official readings are held in app memory. Sample Preview does not query Google or display real quota data. No plugin or Node.js dependency is required.

Run the synthetic quota parser checks on macOS:

```sh
swiftc -swift-version 6 -parse-as-library Sources/UsageDashboard/Models/TelemetryModels.swift Sources/UsageDashboard/Services/LogParsers.swift Scripts/verify_provider_quotas.swift -o /tmp/verify-provider-quotas
/tmp/verify-provider-quotas
```

### Display currency

Choose USD, HKD, EUR, GBP, JPY, CNY, TWD, CAD or AUD in the Dashboard or menu-bar popover. USD is the default; a supported currency matching your macOS region is suggested, never automatically selected. One selection applies to all cost estimates and is remembered. Existing USD and HKD choices migrate; the old split mode becomes USD.

For a non-USD selection the app looks up a reference exchange rate using [Frankfurter](https://frankfurter.dev/). Only the currency pair is requested; no usage data, credentials, or account details are sent. The rate and source date are shown in the currency menu and the Rates panel. An eligible cached quote works offline for up to seven days from its source date; without one, costs are explicitly shown in USD until a usable quote is available. Use **Refresh exchange rate** in the menu to retry. These are converted cost estimates, not billing amounts. Model price inputs are always in USD.

On macOS, run the currency fixture (add `--live` to check the public rate endpoint):

```bash
swiftc -swift-version 6 -parse-as-library Sources/UsageDashboard/{Models,Services}/*.swift Scripts/verify_currencies.swift -o /tmp/verify-currencies
/tmp/verify-currencies
```

## Documentation release checklist

- Update this README and edition-specific handover or release notes in the same change as the feature.
- For a visible change, regenerate affected screenshots from that edition with synthetic data. Check the images, captions and relative links before publishing. Never copy private screenshots, account details, live usage or settings into the public repository.
