// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import 'autotyper_view.dart';
import 'keyboard_view.dart';
import 'qr_scan_sheet.dart';
import 'settings_view.dart';
import 'update_service.dart';
import 'widgets/minimized_player_orb.dart';

class HomeShell extends StatefulWidget {
  final AppState state;

  const HomeShell({super.key, required this.state});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  int _tab = 0;
  int _prevTab = 0;
  int _slideDir = 1;
  Offset? _orbOffset;
  Offset? _dragStartGlobal;
  Offset? _dragStartOrb;
  late final AnimationController _tabAnim;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      value: 1.0,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) checkAndNotifyOnStartup(context);
    });
  }

  @override
  void dispose() {
    _tabAnim.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _selectTab(int next) {
    if (next == _tab) return;
    setState(() {
      _prevTab = _tab;
      _slideDir = next > _tab ? 1 : -1;
      _tab = next;
    });
    _tabAnim.forward(from: 0.0);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.state.refreshBtState();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final pages = [
          KeyboardView(state: widget.state),
          AutoTyperView(state: widget.state),
          SettingsView(
            state: widget.state,
            onOpenVsCodeConnect: () => showWsConnectSheet(context, widget.state),
          ),
        ];

        final runner = widget.state.runner;
        final pct = runner.totalCharsTarget > 0
            ? (runner.totalCharsTyped / runner.totalCharsTarget).clamp(0.0, 1.0)
            : 0.0;
        final showOrb = _tab != 1 && runner.isRunning;

        return Scaffold(
          body: Stack(
            children: [
              AnimatedBuilder(
                animation: _tabAnim,
                builder: (context, _) {
                  final raw = _tabAnim.value;
                  final slide = Curves.easeOutQuart.transform(raw);
                  final fadeIn = Curves.easeOutCubic.transform(
                    ((raw - 0.12) / 0.88).clamp(0.0, 1.0),
                  );
                  final fadeOut = 1.0 -
                      Curves.easeInCubic.transform(
                        (raw / 0.45).clamp(0.0, 1.0),
                      );
                  final animating = raw < 1.0 && _prevTab != _tab;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      for (var i = 0; i < pages.length; i++)
                        Builder(
                          builder: (context) {
                            final isCurrent = i == _tab;
                            final isOutgoing = animating && i == _prevTab;
                            final visible = isCurrent || isOutgoing;
                            final dx = isCurrent
                                ? (1.0 - slide) * 28.0 * _slideDir
                                : isOutgoing
                                    ? -slide * 16.0 * _slideDir
                                    : 0.0;
                            final opacity = isCurrent
                                ? (animating ? fadeIn : 1.0)
                                : isOutgoing
                                    ? fadeOut
                                    : 0.0;
                            return Offstage(
                              offstage: !visible,
                              child: TickerMode(
                                enabled: visible,
                                child: IgnorePointer(
                                  ignoring: !isCurrent,
                                  child: Opacity(
                                    opacity: opacity,
                                    child: Transform.translate(
                                      offset: Offset(dx, 0),
                                      child: pages[i],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  );
                },
              ),
              if (showOrb)
                Builder(
                  builder: (context) {
                    const orbSize = 70.0;
                    final size = MediaQuery.of(context).size;
                    final current = _orbOffset ??
                        Offset(size.width - orbSize - 16, size.height * 0.42);
                    final left = current.dx.clamp(12.0, size.width - orbSize - 12.0);
                    final top = current.dy.clamp(56.0, size.height - 160.0);
                    return Positioned(
                      left: left,
                      top: top,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (d) {
                          _dragStartGlobal = d.globalPosition;
                          _dragStartOrb = Offset(left, top);
                        },
                        onPanUpdate: (d) {
                          final startG = _dragStartGlobal;
                          final startO = _dragStartOrb;
                          if (startG == null || startO == null) return;
                          final next = startO + (d.globalPosition - startG);
                          setState(() {
                            _orbOffset = Offset(
                              next.dx.clamp(12.0, size.width - orbSize - 12.0),
                              next.dy.clamp(56.0, size.height - 160.0),
                            );
                          });
                        },
                        onPanEnd: (_) {
                          _dragStartGlobal = null;
                          _dragStartOrb = null;
                        },
                        child: MinimizedPlayerOrb(
                          progress: runner.totalCharsTarget > 0 ? pct : null,
                          percent: (pct * 100).round(),
                          isPaused: runner.isPaused,
                          onTap: () => _selectTab(1),
                          onLongPress: () =>
                              runner.isPaused ? runner.resume() : runner.pause(),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: _selectTab,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.keyboard_outlined),
                selectedIcon: Icon(Icons.keyboard_rounded),
                label: 'Keyboard',
              ),
              NavigationDestination(
                icon: Icon(CupertinoIcons.sparkles),
                selectedIcon: Icon(CupertinoIcons.sparkles),
                label: 'Auto typer',
              ),
              NavigationDestination(
                icon: Icon(CupertinoIcons.gear_alt),
                selectedIcon: Icon(CupertinoIcons.gear_alt_fill),
                label: 'Settings',
              ),
            ],
          ),
        );
      },
    );
  }
}
