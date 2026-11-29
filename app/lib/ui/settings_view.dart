// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import '../core/ai_models.dart';
import '../core/config.dart';
import '../core/keymap.dart';
import 'ai_studio_sheet.dart';
import 'theme.dart';
import 'update_service.dart';
import 'widgets/m3e_button.dart';
import 'widgets/m3e_button_group.dart';

class SettingsView extends StatelessWidget {
  final AppState state;
  final VoidCallback? onOpenVsCodeConnect;

  const SettingsView({
    super.key,
    required this.state,
    this.onOpenVsCodeConnect,
  });

  @override
  Widget build(BuildContext context) {
    final cfg = state.config;
    final hid = state.hidStatus;
    final cs = Theme.of(context).colorScheme;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        children: [
          Text('Settings', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 4),
          Text(
            'Make Remote Coder feel like yours.',
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 18),

          // Appearance Card (exact Screenshot 3 layout)
          _KoderCard(
            icon: CupertinoIcons.paintbrush,
            title: 'Appearance',
            children: [
              _SwitchRow(
                title: 'Dark theme',
                subtitle: 'Deep charcoal keyboard surface',
                value: cfg.darkTheme,
                onChanged: (v) => state.updateConfig(cfg.copyWith(darkTheme: v)),
              ),
              if (cfg.darkTheme)
                _SwitchRow(
                  title: 'AMOLED pure black',
                  subtitle: 'True #000000 OLED background',
                  value: cfg.amoledBlack,
                  onChanged: (v) =>
                      state.updateConfig(cfg.copyWith(amoledBlack: v)),
                ),
              _SwitchRow(
                title: 'Haptic feedback',
                subtitle: 'A small tap on every key',
                value: cfg.hapticsEnabled,
                onChanged: (v) =>
                    state.updateConfig(cfg.copyWith(hapticsEnabled: v)),
              ),
              _SwitchRow(
                title: 'Shifted symbol hints',
                subtitle: 'Show ! above 1, @ above 2',
                value: cfg.shiftedHints,
                onChanged: (v) =>
                    state.updateConfig(cfg.copyWith(shiftedHints: v)),
              ),
              const SizedBox(height: 12),
              Text('Color scheme',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final preset in expressiveSeeds)
                    _SchemeChip(
                      preset: preset,
                      selected: cfg.seedColorValue == preset.colorValue,
                      onTap: () => state.updateConfig(
                          cfg.copyWith(seedColorValue: preset.colorValue)),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Key size', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 10),
              M3eButtonGroup<KeySizeOption>.single(
                connected: true,
                showCheckmark: false,
                items: const [
                  M3eGroupItem(value: KeySizeOption.compact, label: 'Compact'),
                  M3eGroupItem(
                      value: KeySizeOption.comfortable, label: 'Balanced'),
                  M3eGroupItem(value: KeySizeOption.large, label: 'Large'),
                ],
                selected: cfg.keySize,
                onChanged: (v) {
                  if (v != null) state.updateConfig(cfg.copyWith(keySize: v));
                },
              ),
            ],
          ),
          const SizedBox(height: 14),

          // VS Code Bridge Card
          _KoderCard(
            icon: CupertinoIcons.chevron_left_slash_chevron_right,
            title: 'VS Code Bridge',
            children: [
              _InfoRow(
                icon: CupertinoIcons.bolt_fill,
                label: 'Extension status',
                value: state.wsConnected
                    ? (state.mirror.workspaceName ?? 'Connected')
                    : 'Not linked',
                onTap: onOpenVsCodeConnect,
              ),
              const SizedBox(height: 10),
              Text('Host shortcuts',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text('Ctrl vs Cmd shortcuts',
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 10),
              M3eButtonGroup<HostOs>.single(
                connected: true,
                showCheckmark: false,
                items: const [
                  M3eGroupItem(
                      value: HostOs.windowsLinux, label: 'Win / Linux (Ctrl)'),
                  M3eGroupItem(value: HostOs.macOs, label: 'macOS (Cmd)'),
                ],
                selected: cfg.hostOs,
                onChanged: (os) {
                  if (os != null) {
                    state.updateConfig(cfg.copyWith(hostOs: os));
                  }
                },
              ),
              const SizedBox(height: 12),
              M3eButton.tonal(
                label: state.wsConnected ? 'Manage connection' : 'Scan QR / Connect',
                icon: CupertinoIcons.qrcode_viewfinder,
                onPressed: onOpenVsCodeConnect,
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Permissions Card (exact Screenshot 3 layout)
          _KoderCard(
            icon: CupertinoIcons.shield_fill,
            title: 'Permissions',
            children: [
              _InfoRow(
                icon: CupertinoIcons.globe,
                label: 'Nearby devices',
                value: hid.hasBtPermissions ? 'Granted' : 'Grant',
                onTap: hid.hasBtPermissions
                    ? null
                    : () => state.hid.requestPermissions(),
              ),
              _InfoRow(
                icon: Icons.bluetooth_rounded,
                label: 'Bluetooth',
                value: hid.bluetoothEnabled ? 'On' : 'Off',
                onTap: hid.bluetoothEnabled
                    ? null
                    : () => state.hid.requestEnableBluetooth(),
              ),
              const SizedBox(height: 12),
              M3eButton.tonal(
                label: 'App settings',
                icon: CupertinoIcons.slider_horizontal_3,
                onPressed: () => state.hid.openAppSettings(),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Background Card (exact Screenshot 3 layout)
          _KoderCard(
            icon: CupertinoIcons.battery_100,
            title: 'Background',
            children: [
              _InfoRow(
                icon: CupertinoIcons.bell,
                label: 'Notifications',
                value: hid.hasNotificationPermission ? 'Allowed' : 'Allow',
                onTap: hid.hasNotificationPermission
                    ? null
                    : () => state.hid.requestPermissions(),
              ),
              _InfoRow(
                icon: CupertinoIcons.bolt_fill,
                label: 'Battery optimization',
                value: hid.batteryExempt ? 'Exempt' : 'Optimize',
                onTap: hid.batteryExempt
                    ? null
                    : () => state.hid.requestBatteryOptimizationExemption(),
              ),
              _SwitchRow(
                title: 'Completion & alert sound',
                subtitle: 'Play notification chime when done or interrupted',
                value: cfg.notifySoundEnabled,
                onChanged: (v) =>
                    state.updateConfig(cfg.copyWith(notifySoundEnabled: v)),
              ),
              const SizedBox(height: 8),
              Text(
                'Exempting Remote Coder keeps long typing sessions running in the background.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 16),

          _KoderCard(
            icon: CupertinoIcons.sparkles,
            title: 'AI Studio (Gemini & Groq)',
            children: [
              M3eButtonGroup<AiProvider>.single(
                connected: true,
                items: const [
                  M3eGroupItem(
                    value: AiProvider.gemini,
                    label: 'Gemini',
                    icon: CupertinoIcons.sparkles,
                  ),
                  M3eGroupItem(
                    value: AiProvider.groq,
                    label: 'Groq',
                    icon: CupertinoIcons.bolt_fill,
                  ),
                ],
                selected: cfg.aiProvider,
                onChanged: (v) {
                  if (v != null) {
                    state.updateConfig(cfg.copyWith(aiProvider: v));
                  }
                },
              ),
              const SizedBox(height: 12),
              Text(
                cfg.aiProvider == AiProvider.gemini
                    ? 'Gemini model'
                    : 'Groq model',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Builder(
                builder: (context) {
                  final presets = cfg.aiProvider == AiProvider.gemini
                      ? geminiModelPresets
                      : groqModelPresets;
                  final activeModel = cfg.aiProvider == AiProvider.gemini
                      ? cfg.geminiModel
                      : cfg.groqModel;
                  final isCustom = !presets.contains(activeModel);
                  return M3eButtonGroup<String>.single(
                    items: [
                      for (final m in presets) M3eGroupItem(value: m, label: m),
                      M3eGroupItem(
                        value: '__custom__',
                        label: isCustom ? activeModel : 'Custom',
                        icon: CupertinoIcons.pencil,
                      ),
                    ],
                    selected: isCustom ? '__custom__' : activeModel,
                    onChanged: (val) {
                      if (val == null) return;
                      if (val == '__custom__') {
                        _promptTextDialog(
                          context,
                          title: 'Custom model ID',
                          initial: activeModel,
                          hint: cfg.aiProvider == AiProvider.gemini
                              ? 'e.g. gemini-4-carbon'
                              : 'e.g. llama-3.3-70b-versatile',
                          multiline: false,
                          onSave: (next) {
                            if (next.trim().isEmpty) return;
                            state.updateConfig(
                              cfg.aiProvider == AiProvider.gemini
                                  ? cfg.copyWith(geminiModel: next.trim())
                                  : cfg.copyWith(groqModel: next.trim()),
                            );
                          },
                        );
                        return;
                      }
                      state.updateConfig(
                        cfg.aiProvider == AiProvider.gemini
                            ? cfg.copyWith(geminiModel: val)
                            : cfg.copyWith(groqModel: val),
                      );
                    },
                  );
                },
              ),
              const SizedBox(height: 12),
              Material(
                color: cs.surfaceContainerHigh.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => showApiKeysSheet(
                    context,
                    state,
                    initialProvider: cfg.aiProvider,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                    child: Row(
                      children: [
                        Icon(
                          CupertinoIcons.lock_shield,
                          size: 20,
                          color: cs.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'API keys (failover stack)',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${parseKeyList(cfg.geminiApiKeys).length} Gemini · ${parseKeyList(cfg.groqApiKeys).length} Groq',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        M3eButton.tonal(
                          size: M3eButtonSize.small,
                          icon: CupertinoIcons.chevron_right,
                          label: 'Manage',
                          onPressed: () => showApiKeysSheet(
                            context,
                            state,
                            initialProvider: cfg.aiProvider,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              _SwitchRow(
                title: 'Auto-extend queue (4-5h+)',
                subtitle: 'Auto-generate next feature files before queue ends',
                value: cfg.autoExtendQueue,
                onChanged: (v) =>
                    state.updateConfig(cfg.copyWith(autoExtendQueue: v)),
              ),
              _SwitchRow(
                title: 'Human false starts',
                subtitle: 'Occasionally draft a short line, pause, then rewrite',
                value: cfg.falseStartsEnabled,
                onChanged: (v) =>
                    state.updateConfig(cfg.copyWith(falseStartsEnabled: v)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _KoderCard(
            icon: CupertinoIcons.arrow_down_circle,
            title: 'Updates',
            children: [
              _InfoRow(
                icon: CupertinoIcons.cloud_download,
                label: 'Check for update',
                value: 'Check',
                onTap: () async {
                  final res = await checkForAppUpdate();
                  if (!context.mounted) return;
                  if (res.error != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Update check failed: ${res.error}')),
                    );
                    return;
                  }
                  if (res.update == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('You are on the latest version (v${res.currentVersion}).'),
                      ),
                    );
                    return;
                  }
                  await showUpdateDialog(context, res.update!, res.currentVersion);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

void _promptTextDialog(
  BuildContext context, {
  required String title,
  required String initial,
  required String hint,
  required bool multiline,
  required ValueChanged<String> onSave,
}) {
  final ctrl = TextEditingController(text: initial);
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        minLines: multiline ? 4 : 1,
        maxLines: multiline ? 8 : 1,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            onSave(ctrl.text);
            Navigator.pop(ctx);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}

class _KoderCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final List<Widget> children;

  const _KoderCard({
    required this.icon,
    required this.title,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: cs.primary),
                const SizedBox(width: 10),
                Text(title, style: Theme.of(context).textTheme.titleLarge),
              ],
            ),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Icon(icon, size: 19, color: cs.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label, style: const TextStyle(fontSize: 15)),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: cs.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SchemeChip extends StatelessWidget {
  final ExpressiveSeedPreset preset;
  final bool selected;
  final VoidCallback onTap;

  const _SchemeChip({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? preset.swatchDark : preset.lightPrimary;
    return Material(
      color: selected
          ? cs.primaryContainer
          : cs.surfaceContainerHigh.withValues(alpha: 0.78),
      borderRadius: BorderRadius.circular(selected ? 14 : 999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(selected ? 14 : 999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 170),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(selected ? 14 : 999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [accent, preset.swatchLight],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                preset.name,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? cs.onPrimaryContainer : cs.onSurface,
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 5),
                Icon(
                  CupertinoIcons.checkmark_alt,
                  size: 13,
                  color: cs.onPrimaryContainer,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
