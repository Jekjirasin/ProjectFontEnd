import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
// import 'config/api_service.dart';
import 'package:safevege/appointmentpage.dart';
import 'package:safevege/certificatepage.dart';
import 'package:safevege/firstpage.dart';
import 'package:safevege/loginadminpage.dart';
import 'package:safevege/loginuserpage.dart';
import 'package:safevege/reportpage.dart';
import 'package:safevege/requestpage.dart';
import 'package:safevege/shopeditpage.dart';
import 'package:safevege/shoppage.dart';
import 'package:safevege/showlocationpage.dart';
import 'package:safevege/adminpage.dart';
import 'package:safevege/showresultspage.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: ".env"); // ✅ โหลดค่าจากไฟล์ .env
  // ApiService.init();
  runApp(const MainApp());
}

class MainApp extends StatelessWidget {
  const MainApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      initialRoute: '/firstpage',
      routes: {
        '/firstpage': (_) => const Firstpage(),
        '/showlocation': (_) => const ShowLocationPage(),
        '/loginuserpage': (_) => const Loginuserpage(),
        '/shoppage': (_) => const Shoppage(),
        '/requestpage': (_) => const Requestpage(),
        '/certificate': (_) => const Certificate(),
        '/shopeditpage': (_) => const Shopeditpage(),
        '/loginadminpage': (_) => const Loginadminpage(),
        '/adminpage': (_) => const Adminpage(),
        '/appointmentpage': (_) => const Appointmentpage(),
        '/reportpage': (_) => const Reportpage(),
        '/showresultspage': (_) => const ShowLocationPage()
      },
    );
  }
}
