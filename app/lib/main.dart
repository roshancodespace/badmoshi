import 'package:material_ui/material_ui.dart';
import 'app_state.dart';
import 'ui/home_shell.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  state.init();
  runApp(RemoteCoderApp(state: state));
}

class RemoteCoderApp extends StatelessWidget {
  final AppState state;

  const RemoteCoderApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => MaterialApp(
        title: 'Remote Coder',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(
          dark: false,
          seedColorValue: state.config.seedColorValue,
        ),
        darkTheme: buildAppTheme(
          dark: true,
          amoled: state.config.amoledBlack,
          seedColorValue: state.config.seedColorValue,
        ),
        themeMode: state.config.darkTheme ? ThemeMode.dark : ThemeMode.light,
        home: HomeShell(state: state),
      ),
    );
  }
}
