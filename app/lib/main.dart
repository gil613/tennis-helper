import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/app_state.dart';
import 'data/weather.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    TennisApp(state: AppState()..load(), weather: WeatherController()..load()),
  );
}
