# Known Issues — My Expense Book

## Environment & Tooling Notes

- **Android Emulators:** No Android Virtual Devices (AVDs) are currently configured on this machine (`flutter emulators` reports none). Android build/emulator verification is pending AVD creation; iOS Simulator (`iOS 26.5`) is available for mobile target verification.
- **Proxy / Network TLS in CLI:** `flutter pub` over HTTPS encounters a TLS handshake error under the local `HTTP_PROXY` configuration; `flutter pub get --offline` resolves cached dependencies cleanly.
