import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:provider/provider.dart';

import 'screens/home/home.dart';
import 'services/rtc_service.dart';
import 'services/signaling_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase
  await Firebase.initializeApp();

  // Initialize Signaling & RTC Service
  final signalingService = SignalingService();
  await signalingService.connect();
  final rtcService = RTCService(signalingService.socket);

  runApp(
    MultiProvider(
      providers: [
        Provider<RTCService>(create: (_) => rtcService),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Video Call',
      theme: ThemeData(
        primarySwatch: Colors.blue,
      ),
      home: const Home(),
    );
  }
}
