import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app.dart';
import 'accounts/account_service.dart';

const String supabaseUrl = 'https://rndxycnvfxrdeyuzmsnw.supabase.co';
const String supabaseKey = 'sb_secret_rf7y26OhE6p3_iaV3RuufA_zit8yL4_';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey);
  runApp(const XiuTaApp(accounts: AccountService()));
}
