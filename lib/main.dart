import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'Database/database_helper.dart';
import 'Database/login_screen.dart';
import 'Database/signup_screen.dart';
import 'bluetooth_device_list.dart';
import 'home_screen.dart';
import 'bin_usage_screen.dart';
import 'conversion_screen.dart';
import 'history_screen.dart';
import 'donation_screen.dart';
import 'my_tickets_screen.dart';
import 'ticket_screen.dart'; // <-- 1. IMPORT THE NEW SCREEN

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Permission.bluetoothScan.request();
  await Permission.bluetoothConnect.request();
  await Permission.locationWhenInUse.request();

  // --- (Your existing login check logic remains unchanged) ---
  final int? loggedInUserId = await DatabaseHelper.instance.getLoggedInUserId();
  Map<String, dynamic>? user;
  String initialRouteName = '/login'; // Default to login

  if (loggedInUserId != null) {
    // If ID exists, try to get user data
    user = await DatabaseHelper.instance.getUserById(loggedInUserId);
    if (user != null) {
      // If user data is found, set initial route to home
      initialRouteName = '/home';
    } else {
      // If user data not found (e.g., deleted), clear the bad ID
      await DatabaseHelper.instance.clearLoggedInUserId();
    }
  }

  runApp(SmartBinApp(
    initialRouteName: initialRouteName,
    user: user,
  ));
}

class SmartBinApp extends StatelessWidget {
  final String initialRouteName;
  final Map<String, dynamic>? user;

  const SmartBinApp({
    super.key,
    required this.initialRouteName,
    this.user,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Smart Bin',
      theme: ThemeData(primarySwatch: Colors.green),
      // --- (Your onGenerateInitialRoutes logic remains unchanged) ---
      onGenerateInitialRoutes: (String initialRoute) {
        if (initialRoute == '/home') {
          return [
            MaterialPageRoute(
              builder: (context) => const HomeScreen(),
              settings: RouteSettings(
                name: '/home',
                arguments: {'user': user},
              ),
            ),
          ];
        }
        return [
          MaterialPageRoute(
            builder: (context) => const LoginScreen(),
            settings: const RouteSettings(name: '/login'),
          ),
        ];
      },
      initialRoute: initialRouteName,

      // --- 3. ADD THE NEW ROUTE HERE ---
      routes: {
        '/login': (context) => const LoginScreen(),
        '/signup': (context) => const SignUpScreen(),
        '/home': (context) => const HomeScreen(),
        '/bluetooth_scan': (context) => const BluetoothDeviceList(),
        '/bin_usage': (context) => const BinUsageScreen(),
        '/convert': (context) => const ConversionScreen(),
        '/history': (context) => const HistoryScreen(),
        '/donate': (context) => const DonationScreen(),
        '/tickets': (context) => const TicketScreen(), // <-- 2. ADD THIS LINE
        '/my_tickets': (context) => const MyTicketsScreen(), // <-- 2. ADD THIS LINE

      },
    );
  }
}
