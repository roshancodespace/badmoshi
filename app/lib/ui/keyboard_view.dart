import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../core/config.dart';
import '../core/keymap.dart';
import '../hid/hid_bridge.dart';
import 'qr_scan_sheet.dart';
import 'widgets/m3e_button.dart';
import 'widgets/m3e_button_group.dart';
import 'widgets/m3e_dropdown.dart';
import 'widgets/workspace_status_pill.dart';

class KeyboardView extends StatefulWidget {
  final AppState state;

  const KeyboardView({super.key, required this.state});

  @override
  State<KeyboardView> createState() => _KeyboardViewState();
}

class _KeyboardViewState extends State<KeyboardView> {
  final GlobalKey<M3eDropdownState<String>> _hostDropdownKey = GlobalKey();
  bool _shift = false;
  bool _ctrl = false;
  bool _symbols = false;
  bool _sendingQuickText = false;

  Future<void> _sendQuickText(String raw) async {
    if (_sendingQuickText || !widget.state.hidStatus.isConnected) return;
    final clean = sanitizeTextForHid(raw);
    if (clean.isEmpty) return;
    setState(() => _sendingQuickText = true);
    try {
      for (var i = 0; i < clean.length; i++) {
        if (!widget.state.hidStatus.isConnected) break;
        final stroke = charToHid(clean[i]);
        if (stroke == null) continue;
        await widget.state.tapHidKey(stroke.usage, modifiers: stroke.modifiers);
        await Future<void>.delayed(const Duration(milliseconds: 14));
      }
    } finally {
      if (mounted) setState(() => _sendingQuickText = false);
    }
  }

  void _showQuickSendSheet() {
    final ctrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Send text to PC',
                        style: Theme.of(ctx).textTheme.titleLarge,
                      ),
                    ),
                    M3eButton.tonal(
                      size: M3eButtonSize.small,
                      icon: CupertinoIcons.doc_on_clipboard,
                      label: 'Paste',
                      onPressed: () async {
                        final clip =
                            await Clipboard.getData(Clipboard.kTextPlain);
                        if (clip?.text != null) {
                          setModalState(() => ctrl.text = clip!.text!);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Text / command / snippet',
                    hintText: 'Type or paste text to send over Bluetooth…',
                  ),
                  onChanged: (_) => setModalState(() {}),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    M3eButton.text(
                      size: M3eButtonSize.small,
                      label: 'Cancel',
                      onPressed: () => Navigator.pop(ctx),
                    ),
                    const SizedBox(width: 8),
                    M3eButton.filled(
                      size: M3eButtonSize.medium,
                      icon: CupertinoIcons.paperplane_fill,
                      label: 'Send',
                      onPressed: ctrl.text.isEmpty
                          ? null
                          : () {
                              final text = ctrl.text;
                              Navigator.pop(ctx);
                              unawaited(_sendQuickText(text));
                            },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _sendHostShortcut(String ch, {bool withShift = false}) async {
    final stroke = charToHid(ch);
    if (stroke == null) return;
    final isMac = widget.state.config.hostOs == HostOs.macOs;
    var mods = isMac ? HidModifiers.lGui : HidModifiers.lCtrl;
    if (withShift) mods |= HidModifiers.lShift;
    await _sendSpecial(stroke.usage, extraModifiers: mods);
  }

  void _haptic() {
    if (widget.state.config.hapticsEnabled) {
      HapticFeedback.lightImpact();
    }
  }

  Future<void> _sendChar(String ch) async {
    _haptic();
    final stroke = charToHid(ch);
    if (stroke == null) return;
    var mods = stroke.modifiers;
    if (_shift && ch.length == 1) {
      mods |= HidModifiers.lShift;
    }
    if (_ctrl) {
      mods |= HidModifiers.lCtrl;
    }
    await widget.state.tapHidKey(stroke.usage, modifiers: mods);
    if (_shift || _ctrl) {
      setState(() {
        _shift = false;
        _ctrl = false;
      });
    }
  }

  Future<void> _sendSpecial(int usage, {int extraModifiers = 0}) async {
    _haptic();
    var mods = extraModifiers;
    if (_ctrl) mods |= HidModifiers.lCtrl;
    if (_shift) mods |= HidModifiers.lShift;
    await widget.state.tapHidKey(usage, modifiers: mods);
    if (_shift || _ctrl) {
      setState(() {
        _shift = false;
        _ctrl = false;
      });
    }
  }

  double _keyHeight(KeySizeOption size) {
    switch (size) {
      case KeySizeOption.compact:
        return 46;
      case KeySizeOption.comfortable:
        return 52;
      case KeySizeOption.large:
        return 60;
    }
  }

  IconData _deviceIcon(int majorClass, bool isConnected) {
    if (isConnected) return Icons.bluetooth_connected_rounded;
    // Android BluetoothClass.Device.Major constants: COMPUTER=0x0100, PHONE=0x0200
    if (majorClass == 0x0200) return Icons.phone_android_rounded;
    if (majorClass == 0x0100) return Icons.computer_rounded;
    return Icons.devices_rounded;
  }

  Future<void> _confirmUnpair(BondedDevice device) async {
    await _hostDropdownKey.currentState?.closeMenu();
    if (!mounted) return;
    final cs = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Unpair ${device.name}?'),
        content: Text(
          'This removes the Bluetooth pairing on your phone. '
          'You may also need to forget this device on ${device.name} before re-pairing.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: cs.error,
              foregroundColor: cs.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Unpair'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await widget.state.unpairDevice(device.address);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Unpaired ${device.name}'
              : 'Could not unpair ${device.name} — try Bluetooth settings',
        ),
      ),
    );
  }

  List<DropdownMenuItem<String>> _buildHostItems(
    BuildContext context,
    HidStatus status,
  ) {
    final cs = Theme.of(context).colorScheme;
    final devices = widget.state.bondedDevices;
    final spoofedName = widget.state.config.spoofedName;
    return [
      for (final d in devices)
        DropdownMenuItem<String>(
          value: d.address,
          child: Builder(
            builder: (_) {
              final isThisConnected =
                  status.deviceAddress == d.address && status.isConnected;
              final subColor = isThisConnected
                  ? cs.onPrimaryContainer.withValues(alpha: 0.74)
                  : cs.onSurfaceVariant;
              return Row(
                children: [
                  Icon(
                    _deviceIcon(d.majorClass, isThisConnected),
                    size: 22,
                    color: isThisConnected ? cs.onPrimaryContainer : cs.onSurface,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.name,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                        const SizedBox(height: 1),
                        Text(
                          isThisConnected
                              ? 'Connected · ${d.address}'
                              : d.address,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: subColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Unpair ${d.name}',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 36,
                    ),
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 20,
                      color: isThisConnected
                          ? cs.onPrimaryContainer.withValues(alpha: 0.8)
                          : cs.onSurfaceVariant,
                    ),
                    onPressed: () => unawaited(_confirmUnpair(d)),
                  ),
                ],
              );
            },
          ),
        ),
      if (status.isConnected)
        DropdownMenuItem<String>(
          value: '__disconnect__',
          child: Row(
            children: [
              Icon(Icons.link_off_rounded, size: 22, color: cs.error),
              const SizedBox(width: 12),
              Text('Disconnect', style: TextStyle(color: cs.error)),
            ],
          ),
        ),
      DropdownMenuItem<String>(
        value: '__discoverable__',
        child: Row(
          children: [
            Icon(CupertinoIcons.globe, size: 21, color: cs.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                devices.isEmpty
                    ? 'Make discoverable to pair'
                    : 'Make discoverable (pair new)',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      DropdownMenuItem<String>(
        value: '__rename__',
        child: Row(
          children: [
            Icon(CupertinoIcons.person, size: 21, color: cs.onSurface),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Keyboard name · $spoofedName',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      DropdownMenuItem<String>(
        value: '__refresh__',
        child: Row(
          children: [
            Icon(
              CupertinoIcons.arrow_counterclockwise,
              size: 20,
              color: cs.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Text(
              'Refresh paired hosts',
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
      DropdownMenuItem<String>(
        value: '__bt_settings__',
        child: Row(
          children: [
            Icon(
              Icons.settings_bluetooth_rounded,
              size: 21,
              color: cs.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Text(
              'Bluetooth settings',
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
    ];
  }

  void _showSpoofSheet() {
    final controller = TextEditingController(
      text: widget.state.config.spoofedName,
    );
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final selectedPreset = spoofedNamePresets.contains(controller.text)
              ? controller.text
              : null;
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Keyboard name',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Host OS caches Bluetooth names when paired — re-pair on PC after changing.',
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: controller,
                      decoration: const InputDecoration(
                        labelText: 'Device name',
                        prefixIcon: Icon(CupertinoIcons.person),
                      ),
                      onChanged: (_) => setModalState(() {}),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Presets',
                      style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    M3eButtonGroup<String>.single(
                      items: [
                        for (final p in spoofedNamePresets)
                          M3eGroupItem(value: p, label: p),
                      ],
                      selected: selectedPreset,
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => controller.text = val);
                        }
                      },
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        M3eButton.text(
                          size: M3eButtonSize.small,
                          label: 'Cancel',
                          onPressed: () => Navigator.pop(ctx),
                        ),
                        const SizedBox(width: 8),
                        M3eButton.filled(
                          size: M3eButtonSize.medium,
                          icon: CupertinoIcons.checkmark_alt,
                          label: 'Apply',
                          onPressed: () {
                            widget.state.setSpoofedName(controller.text);
                            Navigator.pop(ctx);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final status = widget.state.hidStatus;
    final cfg = widget.state.config;
    final keyH = _keyHeight(cfg.keySize);

    String headline;
    String subtitle;
    switch (status.state) {
      case HidConnectionState.connected:
        subtitle = 'Connected to';
        headline = status.deviceName ?? status.deviceAddress ?? 'Host PC';
      case HidConnectionState.connecting:
        subtitle = 'Connecting to';
        headline = 'Paired host…';
      case HidConnectionState.missingPermissions:
        subtitle = 'Permission needed';
        headline = 'Grant Bluetooth access';
      case HidConnectionState.bluetoothOff:
        subtitle = 'Bluetooth is off';
        headline = 'Turn on Bluetooth';
      case HidConnectionState.unregistered:
      case HidConnectionState.disconnected:
        subtitle = 'Ready to connect';
        headline = 'Select a paired host';
    }

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Calm Top Header + Live VS Code Dot
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        'Keyboard',
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    WorkspaceStatusPill(
                      connected: widget.state.wsConnected,
                      workspaceName: widget.state.mirror.workspaceName,
                      onTap: () => showWsConnectSheet(context, widget.state),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Top Connected-to Header Tile with anchored M3E paired-host dropdown
                M3eDropdown<String>(
                  key: _hostDropdownKey,
                  value: status.isConnected ? status.deviceAddress : null,
                  items: _buildHostItems(context, status),
                  itemPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  itemFontSize: 15.5,
                  itemMinHeight: 56,
                  maxMenuHeight: 420,
                  onOpen: () => unawaited(widget.state.refreshBondedDevices()),
                  onChanged: (val) {
                    if (val == null) return;
                    if (val == '__disconnect__') {
                      widget.state.disconnectDevice();
                    } else if (val == '__discoverable__') {
                      widget.state.hid.requestDiscoverable();
                    } else if (val == '__rename__') {
                      _showSpoofSheet();
                    } else if (val == '__refresh__') {
                      unawaited(widget.state.refreshBtState());
                    } else if (val == '__bt_settings__') {
                      widget.state.hid.openBluetoothSettings();
                    } else {
                      widget.state.connectToDevice(val);
                    }
                  },
                  triggerBuilder: (context, isOpen, toggle) => M3eMorphSurface(
                    color: status.isConnected
                        ? cs.primaryContainer
                        : cs.surfaceContainerLow,
                    restRadius: 28,
                    pressedRadius: 16,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 18,
                    ),
                    onTap: () {
                      if (!status.hasBtPermissions) {
                        widget.state.hid.requestPermissions();
                      } else if (!status.bluetoothEnabled) {
                        widget.state.hid.requestEnableBluetooth();
                      } else {
                        toggle();
                      }
                    },
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: status.isConnected
                                ? cs.primary
                                : cs.surfaceContainerHighest,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            status.isConnected
                                ? CupertinoIcons.link
                                : Icons.bluetooth_rounded,
                            size: 22,
                            color: status.isConnected
                                ? cs.onPrimary
                                : cs.onSurface,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                subtitle,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: status.isConnected
                                      ? cs.onPrimaryContainer.withValues(
                                          alpha: 0.78,
                                        )
                                      : cs.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                headline,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.35,
                                  color: status.isConnected
                                      ? cs.onPrimaryContainer
                                      : cs.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                        AnimatedRotation(
                          turns: isOpen ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          child: Icon(
                            CupertinoIcons.chevron_down,
                            size: 20,
                            color: status.isConnected
                                ? cs.onPrimaryContainer
                                : cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Cascading stacked action hierarchy (narrower than main host card)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FractionallySizedBox(
                      widthFactor: 0.82,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: _QuickActionTile(
                          icon: Icons.bluetooth_rounded,
                          label: status.bluetoothEnabled
                              ? 'Bluetooth on'
                              : 'Turn on Bluetooth',
                          active: status.bluetoothEnabled,
                          height: 46,
                          fontSize: 13.5,
                          onTap: () {
                            if (!status.hasBtPermissions) {
                              widget.state.hid.requestPermissions();
                            } else if (!status.bluetoothEnabled) {
                              widget.state.hid.requestEnableBluetooth();
                            } else {
                              _hostDropdownKey.currentState?.toggleMenu();
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FractionallySizedBox(
                      widthFactor: 0.64,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 250),
                        child: _QuickActionTile(
                          icon: CupertinoIcons.person,
                          label: 'Name · ${cfg.spoofedName}',
                          height: 42,
                          fontSize: 13,
                          onTap: _showSpoofSheet,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FractionallySizedBox(
                      widthFactor: 0.46,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 185),
                        child: _QuickActionTile(
                          icon: CupertinoIcons.globe,
                          label: 'Discoverable',
                          height: 38,
                          fontSize: 12.5,
                          onTap: () => widget.state.hid.requestDiscoverable(),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Middle breathing space + CapsLock alert + Quick-send text bar
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (status.capsLockOn)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: cs.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              CupertinoIcons.exclamationmark_triangle_fill,
                              size: 15,
                              color: cs.onErrorContainer,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              'Host CapsLock is ON',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: cs.onErrorContainer,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const Spacer(),
                  if (status.isConnected) ...[
                    Row(
                      children: [
                        for (final m in [
                          ('Esc', () => _sendSpecial(HidSpecialKey.escape)),
                          ('Tab', () => _sendSpecial(HidSpecialKey.tab)),
                          (
                            cfg.hostOs == HostOs.macOs ? '⌘S' : 'Ctrl+S',
                            () {
                              final s = saveShortcut(cfg.hostOs);
                              _sendSpecial(
                                s.usage,
                                extraModifiers: s.modifiers,
                              );
                            },
                          ),
                          (
                            cfg.hostOs == HostOs.macOs ? '⌘Z' : 'Undo',
                            () => _sendHostShortcut('z'),
                          ),
                        ]) ...[
                          Expanded(
                            child: M3eButton.tonal(
                              size: M3eButtonSize.small,
                              backgroundColor: cs.surfaceContainerLow,
                              foregroundColor: cs.onSurface,
                              label: m.$1,
                              onPressed: m.$2,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        M3eDropdown<String>(
                          value: null,
                          isExpanded: false,
                          onChanged: (action) {
                            switch (action) {
                              case 'send_text':
                                _showQuickSendSheet();
                              case 'redo':
                                _sendHostShortcut(
                                  cfg.hostOs == HostOs.macOs ? 'z' : 'y',
                                  withShift: cfg.hostOs == HostOs.macOs,
                                );
                              case 'copy':
                                _sendHostShortcut('c');
                              case 'paste':
                                _sendHostShortcut('v');
                              case 'all':
                                _sendHostShortcut('a');
                              case 'comment':
                                _sendHostShortcut('/');
                              case 'nav':
                                final s = navigateShortcut(cfg.hostOs);
                                _sendSpecial(s.usage,
                                    extraModifiers: s.modifiers);
                              case 'del':
                                _sendSpecial(HidSpecialKey.delete);
                            }
                          },
                          items: [
                            const DropdownMenuItem(
                              value: 'send_text',
                              child: Text('Send text / paste…'),
                            ),
                            DropdownMenuItem(
                              value: 'redo',
                              child: Text(cfg.hostOs == HostOs.macOs
                                  ? 'Redo (⌘⇧Z)'
                                  : 'Redo (Ctrl+Y)'),
                            ),
                            const DropdownMenuItem(
                              value: 'copy',
                              child: Text('Copy'),
                            ),
                            const DropdownMenuItem(
                              value: 'paste',
                              child: Text('Paste'),
                            ),
                            const DropdownMenuItem(
                              value: 'all',
                              child: Text('Select All'),
                            ),
                            const DropdownMenuItem(
                              value: 'comment',
                              child: Text('Toggle Comment'),
                            ),
                            const DropdownMenuItem(
                              value: 'nav',
                              child: Text('Quick Open'),
                            ),
                            const DropdownMenuItem(
                              value: 'del',
                              child: Text('Forward Delete'),
                            ),
                          ],
                          triggerBuilder: (context, isOpen, toggle) => Material(
                            color: isOpen
                                ? cs.primaryContainer
                                : cs.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(isOpen ? 12 : 18),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: toggle,
                              child: SizedBox(
                                height: 36,
                                width: 42,
                                child: Icon(
                                  Icons.more_horiz_rounded,
                                  size: 18,
                                  color: isOpen
                                      ? cs.onPrimaryContainer
                                      : cs.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Full-bleed rounded keyboard container (keyboard keys only)
          Container(
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
            child: _symbols
                ? _buildSymbolsLayout(keyH)
                : _buildQwertyLayout(keyH, cfg.shiftedHints),
          ),
        ],
      ),
    );
  }

  Widget _buildQwertyLayout(double keyH, bool hints) {
    const digits = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'];
    const shiftHints = ['!', '@', '#', r'$', '%', '^', '&', '*', '(', ')'];
    const row1 = ['q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p'];
    const row2 = ['a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l'];
    const row3 = ['z', 'x', 'c', 'v', 'b', 'n', 'm'];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: List.generate(digits.length, (i) {
            return Expanded(
              child: _KeyCap(
                height: keyH,
                label: digits[i],
                hint: hints ? shiftHints[i] : null,
                onTap: () => _sendChar(_shift ? shiftHints[i] : digits[i]),
              ),
            );
          }),
        ),
        const SizedBox(height: 6),
        Row(
          children: row1
              .map(
                (k) => Expanded(
                  child: _KeyCap(
                    height: keyH,
                    label: k.toUpperCase(),
                    onTap: () => _sendChar(_shift ? k.toUpperCase() : k),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            ...row2.map(
              (k) => Expanded(
                child: _KeyCap(
                  height: keyH,
                  label: k.toUpperCase(),
                  onTap: () => _sendChar(_shift ? k.toUpperCase() : k),
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: _KeyCap(
                height: keyH,
                icon: CupertinoIcons.delete_left,
                accent: true,
                onTap: () => _sendSpecial(HidSpecialKey.backspace),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: _KeyCap(
                height: keyH,
                icon: _shift ? CupertinoIcons.shift_fill : CupertinoIcons.shift,
                active: _shift,
                accent: true,
                onTap: () {
                  _haptic();
                  setState(() => _shift = !_shift);
                },
              ),
            ),
            Expanded(
              child: _KeyCap(
                height: keyH,
                label: 'Ctrl',
                fontSize: 12,
                active: _ctrl,
                accent: true,
                onTap: () {
                  _haptic();
                  setState(() => _ctrl = !_ctrl);
                },
              ),
            ),
            ...row3.map(
              (k) => Expanded(
                child: _KeyCap(
                  height: keyH,
                  label: k.toUpperCase(),
                  onTap: () => _sendChar(_shift ? k.toUpperCase() : k),
                ),
              ),
            ),
            Expanded(
              child: _KeyCap(
                height: keyH,
                icon: CupertinoIcons.return_icon,
                accent: true,
                onTap: () => _sendSpecial(HidSpecialKey.enter),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _bottomRow(keyH),
      ],
    );
  }

  Widget _buildSymbolsLayout(double keyH) {
    const s1 = ['~', '`', '!', '@', '#', r'$', '%', '^', '&', '*'];
    const s2 = ['(', ')', '-', '_', '=', '+', '[', ']', '{', '}'];
    const s3 = [r'\', '|', ';', ':', "'", '"', ',', '.', '/', '?'];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _charRow(s1, keyH),
        const SizedBox(height: 6),
        _charRow(s2, keyH),
        const SizedBox(height: 6),
        _charRow(s3, keyH),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: _KeyCap(
                height: keyH,
                label: 'Tab',
                accent: true,
                onTap: () => _sendSpecial(HidSpecialKey.tab),
              ),
            ),
            Expanded(
              flex: 2,
              child: _KeyCap(
                height: keyH,
                label: 'Home',
                onTap: () => _sendSpecial(HidSpecialKey.home),
              ),
            ),
            Expanded(
              flex: 2,
              child: _KeyCap(
                height: keyH,
                label: 'End',
                onTap: () => _sendSpecial(HidSpecialKey.end),
              ),
            ),
            Expanded(
              flex: 2,
              child: _KeyCap(
                height: keyH,
                icon: CupertinoIcons.delete_left,
                accent: true,
                onTap: () => _sendSpecial(HidSpecialKey.backspace),
              ),
            ),
            Expanded(
              flex: 2,
              child: _KeyCap(
                height: keyH,
                label: 'Enter',
                accent: true,
                onTap: () => _sendSpecial(HidSpecialKey.enter),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _bottomRow(keyH),
      ],
    );
  }

  Widget _charRow(List<String> chars, double keyH) {
    return Row(
      children: chars
          .map(
            (c) => Expanded(
              child: _KeyCap(height: keyH, label: c, onTap: () => _sendChar(c)),
            ),
          )
          .toList(),
    );
  }

  Widget _bottomRow(double keyH) {
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: _KeyCap(
            height: keyH,
            label: _symbols ? 'ABC' : '123',
            accent: true,
            onTap: () {
              _haptic();
              setState(() => _symbols = !_symbols);
            },
          ),
        ),
        Expanded(
          flex: 5,
          child: _KeyCap(
            height: keyH,
            label: 'Space',
            onTap: () => _sendSpecial(HidSpecialKey.space),
          ),
        ),
        Expanded(
          child: _KeyCap(
            height: keyH,
            icon: CupertinoIcons.arrow_left,
            onTap: () => _sendSpecial(HidSpecialKey.left),
          ),
        ),
        Expanded(
          child: _KeyCap(
            height: keyH,
            icon: CupertinoIcons.arrow_down,
            onTap: () => _sendSpecial(HidSpecialKey.down),
          ),
        ),
        Expanded(
          child: _KeyCap(
            height: keyH,
            icon: CupertinoIcons.arrow_up,
            onTap: () => _sendSpecial(HidSpecialKey.up),
          ),
        ),
        Expanded(
          child: _KeyCap(
            height: keyH,
            icon: CupertinoIcons.arrow_right,
            onTap: () => _sendSpecial(HidSpecialKey.right),
          ),
        ),
      ],
    );
  }
}

class _QuickActionTile extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool active;
  final double height;
  final double fontSize;
  final VoidCallback onTap;

  const _QuickActionTile({
    required this.icon,
    required this.label,
    this.active = false,
    this.height = 42,
    this.fontSize = 13,
    required this.onTap,
  });

  @override
  State<_QuickActionTile> createState() => _QuickActionTileState();
}

class _QuickActionTileState extends State<_QuickActionTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = widget.active ? cs.primaryContainer : cs.surfaceContainerLow;
    final fg = widget.active ? cs.onPrimaryContainer : cs.onSurface;
    final radius = _pressed ? 12.0 : widget.height / 2;

    return AnimatedScale(
      scale: _pressed ? 0.97 : 1.0,
      duration: const Duration(milliseconds: 160),
      curve: const Cubic(0.38, 1.45, 0.25, 1.0),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: const Cubic(0.38, 1.45, 0.25, 1.0),
        height: widget.height,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (v) {
              if (_pressed != v) setState(() => _pressed = v);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  Icon(widget.icon, size: 16, color: fg),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: widget.fontSize,
                        fontWeight: widget.active
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyCap extends StatefulWidget {
  final double height;
  final String? label;
  final String? hint;
  final double fontSize;
  final IconData? icon;
  final bool accent;
  final bool active;
  final VoidCallback onTap;

  const _KeyCap({
    required this.height,
    this.label,
    this.hint,
    this.fontSize = 16,
    this.icon,
    this.accent = false,
    this.active = false,
    required this.onTap,
  });

  @override
  State<_KeyCap> createState() => _KeyCapState();
}

class _KeyCapState extends State<_KeyCap> {
  static const _spring = Cubic(0.38, 1.45, 0.25, 1.0);
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = widget.active
        ? cs.primary
        : _pressed
        ? (widget.accent ? cs.primary : cs.primaryContainer)
        : widget.accent
        ? cs.primaryContainer
        : cs.surfaceContainerHighest;
    final fg = widget.active || (_pressed && widget.accent)
        ? cs.onPrimary
        : widget.accent || _pressed
        ? cs.onPrimaryContainer
        : cs.onSurface;
    final radius = _pressed
        ? 10.0
        : widget.active
        ? 14.0
        : widget.height / 2;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2.5),
      child: AnimatedScale(
        scale: _pressed ? 0.92 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: _spring,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          curve: _spring,
          height: widget.height,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(radius),
            child: InkWell(
              onTap: widget.onTap,
              onHighlightChanged: (v) {
                if (_pressed != v) setState(() => _pressed = v);
              },
              borderRadius: BorderRadius.circular(radius),
              child: Center(
                child: widget.icon != null
                    ? Icon(widget.icon, size: 20, color: fg)
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (widget.hint != null)
                            Text(
                              widget.hint!,
                              style: TextStyle(
                                fontSize: 9.5,
                                color: fg.withValues(alpha: 0.55),
                                height: 1.0,
                              ),
                            ),
                          Text(
                            widget.label ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            style: TextStyle(
                              fontSize: widget.fontSize,
                              fontWeight: FontWeight.w500,
                              color: fg,
                              height: 1.15,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
