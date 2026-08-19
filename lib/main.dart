import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'firebase_options.dart' as foodhub;
import 'firebase_options_ai.dart' as theais;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: foodhub.DefaultFirebaseOptions.currentPlatform,
  );

  if (!Firebase.apps.any((app) => app.name == 'theais')) {
    await Firebase.initializeApp(
      name: 'theais',
      options: theais.DefaultFirebaseOptions.currentPlatform,
    );
  }

  runApp(const ProviderScope(child: FoodHubApp()));
}
