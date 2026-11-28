// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:material_ui/material_ui.dart';
import '../app_state.dart';
import 'autotyper_view.dart';
import 'keyboard_view.dart';
import 'qr_scan_sheet.dart';
import 'settings_view.dart';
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
      duration: const Duration(milliseconds: 220),
      value: 1.0,
    );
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
                builder: (context, child) {
                  final t = Curves.easeOutCubic.transform(_tabAnim.value);
                  return Opacity(
                    opacity: 0.35 + 0.65 * t,
                    child: Transform.translate(
                      offset: Offset((1.0 - t) * 24.0 * _slideDir, 0),
                      child: child,
                    ),
                  );
                },
                child: IndexedStack(index: _tab, children: pages),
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
