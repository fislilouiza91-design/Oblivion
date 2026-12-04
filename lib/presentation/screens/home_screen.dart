import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/desktop_shell.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/geo_endpoint.dart';
import '../../data/models/tunnel_status.dart';
import '../../data/models/tunnel_settings.dart';
import '../../l10n/generated/app_localizations.dart';
import '../providers/tunnel_providers.dart';
import '../widgets/connect_switch.dart';
import '../widgets/flag_icon.dart';
import '../widgets/login_code_dialog.dart';
import '../widgets/screen_header.dart';
import 'about_screen.dart';
import 'logs_screen.dart';
import 'settings_screen.dart';
import 'vpn_gate_screen.dart';

String? failureText(
  L10n l10n,
  TunnelStatus status, {
  required bool echKeyMissing,
}) {
  if (status.stage != TunnelStage.failed) return null;
  if (echKeyMissing) return l10n.echKeyMissing;
  final reason = status.message?.trim();
  return reason == null || reason.isEmpty ? null : reason;
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  String _stateLabel(L10n l10n, TunnelStage stage) => switch (stage) {
    TunnelStage.disconnected => l10n.stateDisconnected,
    TunnelStage.connecting => l10n.stateConnecting,
    TunnelStage.validating => l10n.stateValidating,
    TunnelStage.connected => l10n.stateConnected,
    TunnelStage.disconnecting => l10n.stateDisconnecting,
    TunnelStage.failed => l10n.stateFailed,
  };

  Future<void> _connect(BuildContext context, WidgetRef ref) async {
    final granted = await ref.read(tunnelProvider.notifier).connect();
    if (granted || !context.mounted) return;

    final l10n = L10n.of(context);
    await showCupertinoDialog<void>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(l10n.vpnPermissionNeeded),
        content: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(l10n.vpnPermissionDenied),
        ),
        actions: <Widget>[
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
  }

  void _open(BuildContext context, Widget page, {bool asSheet = false}) {
    Navigator.of(context).push(
      CupertinoPageRoute<void>(builder: (_) => page, fullscreenDialog: asSheet),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final l10n = L10n.of(context);

    final status = ref.watch(tunnelProvider);
    final settings = ref.watch(tunnelSettingsProvider);
    final session = ref.watch(sessionSettingsProvider) ?? settings;
    final geo = ref.watch(geoProvider);
    final showMode =
        status.stage.isActive ||
        status.stage == TunnelStage.connecting ||
        status.stage == TunnelStage.validating;

    ref.listen<LoginCodeRequest?>(loginCodeProvider, (previous, next) {
      if (next != null) showLoginCodeDialog(context);
    });

    final degraded =
        DesktopShell.isSupported &&
        status.stage.isActive &&
        settings.tunnelMode &&
        !status.tunnelDeviceUp;

    final failure = failureText(
      l10n,
      status,
      echKeyMissing: ref.watch(echKeyMissingProvider),
    );

    return CupertinoPageScaffold(
      backgroundColor: palette.canvas,
      child: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 8, 0),
              child: Row(
                children: <Widget>[
                  IconButtonPlain(
                    icon: CupertinoIcons.info_circle,
                    onTap: () =>
                        _open(context, const AboutScreen(), asSheet: true),
                  ),
                  const Spacer(),
                  IconButtonPlain(
                    icon: CupertinoIcons.doc_text,
                    onTap: () => _open(context, const LogsScreen()),
                  ),
                  IconButtonPlain(
                    icon: CupertinoIcons.settings,
                    onTap: () => _open(context, const SettingsScreen()),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Text(
                        l10n.appName.toUpperCase(),
                        textDirection: TextDirection.ltr,
                        style: AppText.wordmark(palette.label),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.appTagline,
                        textAlign: TextAlign.center,
                        style: AppText.state(palette.primary),
                      ),
                      const SizedBox(height: 26),
                      ServerLocationPicker(
                        selectedCountry: settings.psiphonCountry,
                        countries: ref.watch(psiphonRegionsProvider),
                        onChanged: (code) => ref
                            .read(tunnelSettingsProvider.notifier)
                            .update((current) {
                              final enabled = current.psiphon == CarrierMode.off
                                  ? current.withPsiphon(CarrierMode.only)
                                  : current;
                              return enabled.copyWith(psiphonCountry: code);
                            }),
                      ),
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        child: CupertinoButton(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          color: palette.card,
                          borderRadius: BorderRadius.circular(13),
                          onPressed: () => _open(context, const VpnGateScreen()),
                          child: Row(
                            children: <Widget>[
                              Icon(CupertinoIcons.globe, color: palette.primary, size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text('Free community VPN servers',
                                  style: AppText.rowTitle(palette.label)),
                              ),
                              Icon(CupertinoIcons.chevron_right,
                                color: palette.labelSecondary, size: 16),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      ConnectSwitch(
                        stage: status.stage,
                        onConnect: () => _connect(context, ref),
                        onDisconnect: () =>
                            ref.read(tunnelProvider.notifier).disconnect(),
                      ),
                      const SizedBox(height: 26),
                      Text(
                        _stateLabel(l10n, status.stage),
                        style: AppText.state(
                          status.stage == TunnelStage.failed
                              ? palette.danger
                              : palette.labelSecondary,
                        ),
                      ),
                      if (showMode)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: ModeBadge(
                            mode: session.modeLabel,
                            live: status.stage.isActive,
                          ),
                        ),
                      if (failure != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                          child: Text(
                            failure,
                            textAlign: TextAlign.center,
                            style: AppText.caption(palette.danger),
                          ),
                        ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 44,
                        child: ConnectionDetail(
                          status: status,
                          geo: geo,
                          warpExit: session.exitIsWarp,
                        ),
                      ),
                      if (degraded)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 6,
                          ),
                          child: Column(
                            children: <Widget>[
                              Text(
                                l10n.tunnelDegraded,
                                textAlign: TextAlign.center,
                                style: AppText.caption(palette.danger),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                l10n.tunnelDegradedHint,
                                textAlign: TextAlign.center,
                                style: AppText.caption(palette.labelSecondary),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ServerLocationPicker extends StatelessWidget {
  const ServerLocationPicker({
    super.key,
    required this.selectedCountry,
    required this.countries,
    required this.onChanged,
  });

  final String selectedCountry;
  final Set<String> countries;
  final ValueChanged<String> onChanged;

  static const Map<String, String> _names = <String, String>{
    'AT': 'Austria', 'AU': 'Australia', 'BE': 'Belgium', 'BG': 'Bulgaria',
    'CA': 'Canada', 'CH': 'Switzerland', 'CZ': 'Czechia', 'DE': 'Germany',
    'DK': 'Denmark', 'EE': 'Estonia', 'ES': 'Spain', 'FI': 'Finland',
    'FR': 'France', 'GB': 'United Kingdom', 'HR': 'Croatia', 'HU': 'Hungary',
    'IE': 'Ireland', 'IN': 'India', 'IT': 'Italy', 'JP': 'Japan',
    'LV': 'Latvia', 'NL': 'Netherlands', 'NO': 'Norway', 'PL': 'Poland',
    'PT': 'Portugal', 'RO': 'Romania', 'RS': 'Serbia', 'SE': 'Sweden',
    'SG': 'Singapore', 'SK': 'Slovakia', 'US': 'United States',
  };

  String _name(String code) => _names[code] ?? code;

  Future<void> _showPicker(BuildContext context) async {
    final palette = context.palette;
    final search = TextEditingController();
    final available = (countries.isEmpty ? psiphonCountries.toSet() : countries)
        .toList()..sort((a, b) => _name(a).compareTo(_name(b)));
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (popupContext) => StatefulBuilder(
        builder: (context, setModalState) {
          final query = search.text.trim().toLowerCase();
          final filtered = available.where((code) =>
            code.toLowerCase().contains(query) ||
            _name(code).toLowerCase().contains(query),
          ).toList();
          return CupertinoPopupSurface(
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.72,
                child: Column(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              'Choose exit country',
                              style: AppText.rowTitle(palette.label),
                            ),
                          ),
                          CupertinoButton(
                            padding: EdgeInsets.zero,
                            onPressed: () => Navigator.of(popupContext).pop(),
                            child: const Text('Done'),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: CupertinoSearchTextField(
                        controller: search,
                        placeholder: 'Search country or code',
                        onChanged: (_) => setModalState(() {}),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final code = filtered[index];
                          final selected = code == selectedCountry;
                          return CupertinoButton(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 8,
                            ),
                            onPressed: () {
                              onChanged(code);
                              Navigator.of(popupContext).pop();
                            },
                            child: Row(
                              children: <Widget>[
                                FlagIcon(countryCode: code),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    _name(code),
                                    style: AppText.rowTitle(palette.label),
                                  ),
                                ),
                                Text(
                                  code,
                                  style: AppText.caption(palette.labelSecondary),
                                ),
                                if (selected) ...<Widget>[
                                  const SizedBox(width: 8),
                                  Icon(CupertinoIcons.check_mark_circled_solid,
                                    color: palette.primary, size: 19),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    search.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final code = selectedCountry.trim().toUpperCase();
    final selectedName = code.isEmpty ? 'Automatic' : _name(code);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'VPN exit location',
            style: AppText.caption(palette.labelSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 7),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            color: palette.card,
            borderRadius: BorderRadius.circular(13),
            onPressed: () => _showPicker(context),
            child: Row(
              children: <Widget>[
                if (code.isNotEmpty) ...<Widget>[
                  FlagIcon(countryCode: code),
                  const SizedBox(width: 10),
                ] else
                  Icon(CupertinoIcons.globe, color: palette.primary, size: 20),
                Expanded(
                  child: Text(
                    selectedName,
                    style: AppText.rowTitle(palette.label),
                  ),
                ),
                Icon(CupertinoIcons.chevron_down,
                  color: palette.labelSecondary, size: 16),
              ],
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Country selection uses Psiphon exit regions. It does not guarantee a residential or datacenter IP.',
            textAlign: TextAlign.center,
            style: AppText.caption(palette.labelSecondary),
          ),
        ],
      ),
    );
  }
}

class ConnectionDetail extends StatelessWidget {
  const ConnectionDetail({
    super.key,
    required this.status,
    required this.geo,
    this.warpExit = true,
  });

  final TunnelStatus status;
  final GeoSnapshot geo;
  final bool warpExit;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = L10n.of(context);

    if (!status.stage.isActive) {
      return const SizedBox.shrink();
    }

    final exit = geo.exit;
    if (exit == null) {
      return Center(
        child: Text(
          l10n.detectingLocation,
          style: AppText.caption(palette.labelSecondary),
        ),
      );
    }

    final place = <String>[
      if (exit.country != null && exit.country!.isNotEmpty)
        exit.country!
      else if (exit.countryCode.isNotEmpty)
        exit.countryCode,
      if (exit.colo != null && exit.colo!.isNotEmpty) exit.colo!,
    ].join('  ·  ');

    final details = <String>[
      if (place.isNotEmpty) place,
      if (exit.isp != null && exit.isp!.isNotEmpty) exit.isp!,
    ].join('  ·  ');

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (exit.countryCode.isNotEmpty) ...<Widget>[
              FlagIcon(countryCode: exit.countryCode),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                exit.ip,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.ltr,
                style: AppText.rowTitle(palette.label),
              ),
            ),
            if (warpExit) ...<Widget>[
              const SizedBox(width: 8),
              _WarpBadge(status: exit.warp),
            ],
          ],
        ),
        if (details.isNotEmpty) ...<Widget>[
          const SizedBox(height: 3),
          Text(
            details,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption(palette.labelSecondary),
          ),
        ],
      ],
    );
  }
}

class ModeBadge extends StatelessWidget {
  const ModeBadge({super.key, required this.mode, this.live = true});

  final String mode;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    if (mode.isEmpty) return const SizedBox.shrink();

    final tone = live ? palette.primary : palette.labelSecondary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        mode,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textDirection: TextDirection.ltr,
        style: AppText.caption(tone).copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _WarpBadge extends StatelessWidget {
  const _WarpBadge({required this.status});

  final WarpStatus status;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    if (status == WarpStatus.unknown) return const SizedBox.shrink();

    final (label, tone) = switch (status) {
      WarpStatus.plus => ('WARP+', palette.primary),
      WarpStatus.on => ('WARP', palette.primary),
      _ => ('WARP OFF', palette.danger),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        textDirection: TextDirection.ltr,
        style: AppText.caption(
          tone,
        ).copyWith(fontSize: 10, fontWeight: FontWeight.w700),
      ),
    );
  }
}
