import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../services/rtc_service.dart';
import '../../widgets/video_view.dart';
import '../room/room.dart';
import '/constants/styles.dart';

class JoinRoom extends StatefulWidget {
  const JoinRoom({Key? key}) : super(key: key);

  @override
  State<JoinRoom> createState() => _JoinRoomState();
}

class _JoinRoomState extends State<JoinRoom> {
  final TextEditingController controller = TextEditingController();
  final RTCVideoRenderer localRenderer = RTCVideoRenderer();
  RTCService? rtc;
  bool _loading = false;
  bool _initialized = false;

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
      debugPrint('Join prepare error: $e');
    }
  }

  Future<void> _onJoin() async {
    final roomId = controller.text.trim();
    if (roomId.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Enter Room ID')));
      return;
    }

    setState(() => _loading = true);
    try {
      await rtc!.joinRoom(roomId);

      if (mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => RoomScreen(rtc!, localRenderer.srcObject),
          ),
        );
      }
    } catch (e) {
      debugPrint('Join failed: $e');
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Join failed: $e')));
    } finally {
      setState(() => _loading = false);
    }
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
      body: Center(
        child: Column(
          children: [
            Flexible(child: VideoView(localRenderer, isMirrored: true)),
            const SizedBox(height: 20),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: size.width * 0.1),
              child: TextField(
                controller: controller,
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
                onPressed: _loading ? null : _onJoin,
                style: RoundedButtonStyle,
                child: _loading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('Join'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
