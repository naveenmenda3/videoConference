import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../services/rtc_service.dart';
import '../../widgets/video_view.dart';
import '../room/room.dart';
import '/constants/styles.dart';

class CreateRoom extends StatefulWidget {
  const CreateRoom({Key? key}) : super(key: key);

  @override
  State<CreateRoom> createState() => _CreateRoomState();
}

class _CreateRoomState extends State<CreateRoom> {
  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  RTCService? rtc;
  bool _loading = false;
  bool _initialized = false;
  String? createdRoomId;

  final TextEditingController controller = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      rtc = Provider.of<RTCService>(context, listen: false);
      _prepare();
    }
  }

  Future<void> _prepare() async {
    try {
      if (!kIsWeb) {
        await [Permission.camera, Permission.microphone].request();
      }
      await localRenderer.initialize();
      await rtc?.initLocalMedia();
      localRenderer.srcObject = rtc?.localStream;
      setState(() {});
    } catch (e) {
      debugPrint('CreateRoom prepare error: $e');
    }
  }

  /// Generate random 6-digit Room ID
  String _generateRoomId() {
    final random = Random();
    return List.generate(6, (_) => random.nextInt(10).toString()).join();
  }

  Future<void> _onCreateRoom() async {
    setState(() => _loading = true);
    try {
      // Actually create room (handles offer & signaling)
      final roomId = await rtc!.createRoom();
      
      // Set the generated Room ID
      createdRoomId = roomId;
      controller.text = createdRoomId!;

      setState(() {}); // Update UI to show Room ID and "Go to Room" button
    } catch (e) {
      debugPrint('Create room error: $e');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Create failed: $e')));
    } finally {
      setState(() => _loading = false);
    }
  }

  void _goToRoom() {
    if (createdRoomId == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RoomScreen(rtc!, localRenderer.srcObject),
      ),
    );
  }

  @override
  void dispose() {
    localRenderer.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      appBar: AppBar(title: const Text("Create Room")),
      body: Center(
        child: Column(
          children: [
            Flexible(child: VideoView(localRenderer, isMirrored: true)),
            const SizedBox(height: 20),

            // Display Room ID if created
            if (createdRoomId != null) ...[
              Padding(
                padding: EdgeInsets.symmetric(horizontal: size.width * 0.2),
                child: TextField(
                  controller: controller,
                  readOnly: true,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  decoration: const InputDecoration(
                    labelText: 'Room ID',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                height: size.height * 0.06,
                width: size.width * 0.7,
                child: ElevatedButton(
                  onPressed: _goToRoom,
                  style: RoundedButtonStyle,
                  child: const Text('Go to Room'),
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Button to create Room if not already created
            if (createdRoomId == null)
              SizedBox(
                height: size.height * 0.06,
                width: size.width * 0.7,
                child: ElevatedButton(
                  onPressed: _loading ? null : _onCreateRoom,
                  style: RoundedButtonStyle,
                  child: _loading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text('Create Room'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
