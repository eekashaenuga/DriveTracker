import 'package:flutter/material.dart';

import 'app/app.dart';
import 'app/theme/dt_fonts.dart';
import 'core/database/app_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  DTFonts.registerLicenses();

  runApp(DriveTrackerApp(database: AppDatabase.production()));
}
