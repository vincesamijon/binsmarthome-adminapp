import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app.dart';

export 'app.dart';

Future<void> main() async {
	WidgetsFlutterBinding.ensureInitialized();
	await Supabase.initialize(
		url: 'https://ccqmuxbblvodzlgrlzcx.supabase.co',
		publishableKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImNjcW11eGJibHZvZHpsZ3JsemN4Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTAxNDYyNjMsImV4cCI6MjEwNTcyMjI2M30.C3QTA4vM2KN_QXqMw5SWK804hg2E6B8lk5ac-XlwKoI',
	);
	runApp(AppliancesApp(authClient: Supabase.instance.client));
}
