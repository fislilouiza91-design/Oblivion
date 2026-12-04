# VPN.lat APK analysis notes

Date: 2026-12-04
Source archive: `VPN.lat.zip` in the repository root
Analysis method: GitHub Actions extraction, Apktool resource/manifest decode, JADX DEX decompilation.

## Confirmed findings

- Package identity: `com.vpn.lat`; application label: `VPN.lat`.
- The APK is a Flutter application.
- The Android manifest declares a real Android VPN service for OpenVPN:
  `de.blinkt.openvpn.core.OpenVPNService`.
- The manifest also declares WireGuard services/backends, including:
  `orban.group.wireguard_flutter.VpnForegroundService` and
  `com.wireguard.android.backend.GoBackend$VpnService`.
- The APK contains advertising SDK components for Google Mobile Ads, Unity Ads, and Meta/Facebook Audience Network.
- The APK contains RevenueCat billing/subscription components. Do not remove or bypass this component from the original app until it is established whether it gates access to the provider's VPN service.
- Firebase configuration resources identify a Realtime Database host named `vpn-lat.firebaseio.com`. This only establishes that the app is configured with that Firebase project; it does not prove that server profiles are publicly readable or that third-party clients are authorized to use them.
- No standalone `.ovpn` or WireGuard profile files were identified in the extracted APK resource inventory.
- The manifest contains the Android VPN permission/service declarations and the expected network/foreground-service permissions.

## Decompilation limitations

- Apktool completed successfully and decoded the manifest, resources, and smali.
- JADX completed its workflow step but returned exit code 3 with 526 decompilation errors; its output is partial and must not be treated as a complete reconstruction.
- Flutter application logic is likely compiled into Flutter AOT/native assets; JADX cannot reconstruct the original Dart project source from that code.
- The original provider's backend has not been queried. No credentials, tokens, or private server profiles were extracted or used.

## Implications for the clean client

The existing Oblivion/NexaVPN project is a separate implementation and its inspected Flutter/Rust source does not include the above advertising or RevenueCat SDK integrations. Continue building the clean client there rather than patching the closed-source VPN.lat APK.

Keep the actual tunnel engines and server-list verification intact. The current build workflow fetches a Psiphon server list and verifies that the resulting APK contains the Psiphon/Aether native libraries and server data. A successful build still needs on-device tunnel testing before it can be called a working VPN.

## Next verification steps

1. Finish the Android arm64 build and inspect the APK packaging verification step.
2. Review the Flutter AOT/native assets and smali around app-specific networking without accessing the provider's Firebase data.
3. Test connection, traffic routing, DNS behavior, reconnect, and disconnect on a real Android device.
4. Only claim VPN.lat server compatibility if the provider explicitly authorizes independent use and the required profile/API contract is documented.
