# Redchurn iOS SDK

Swift SDK for [Redchurn](https://redchurn.io) — cancel save, billing recovery, and win-back flows for iOS apps using RevenueCat.

- **SwiftUI** components ready to drop in
- **UIKit** friendly via `ObservableObject` controllers
- **Remote-driven**: titles, offers, and on/off toggles edited in the dashboard, no release needed
- **Fail-safe**: never throws into your app, never blocks cancellation

## Quick install (Swift Package Manager)

In Xcode → File → Add Packages → enter:

```
https://github.com/redchurn/swift-sdk
```

Or in `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/redchurn/swift-sdk", from: "0.3.0")
]
```

## Quick start

```swift
import Redchurn
import SwiftUI

@main
struct MyApp: App {
    init() {
        Redchurn.configure(
            sdkKey: "rdchrn_live_...",
            rcAppUserId: Purchases.shared.appUserID
        )
    }

    var body: some Scene {
        WindowGroup { RootView() }
    }
}
```

Full docs: [docs/sdk_swift.md](../../docs/sdk_swift.md)

Minimum iOS: **15.0** · Swift: **5.9+**
