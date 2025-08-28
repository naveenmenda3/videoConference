import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import '../../services/rtc_service.dart';
import '../widgets/video_view.dart';
import '../widgets/meeting_action_bar.dart';
import '../home/home.dart';

class RoomScreen extends StatefulWidget {
  final RTCService rtcService;
  final MediaStream? localStream;

  const RoomScreen(this.rtcService, this.localStream, {Key? key}) : super(key: key);

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  final RTCVideoRenderer _localVideo = RTCVideoRenderer();
  final RTCVideoRenderer _remoteVideo = RTCVideoRenderer();

  bool isMicEnabled = true;
  bool isWebcamEnabled = true;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _initRenderers();
    }
  }

  Future<void> _initRenderers() async {
    await _localVideo.initialize();
    await _remoteVideo.initialize();

    // bind local video
    _localVideo.srcObject = widget.localStream ?? widget.rtcService.localStream;
    debugPrint('[RoomScreen] Local video bound ✅');

    // if remote stream already exists (arrived before UI bound), attach it now
    final cachedRemote = widget.rtcService.remoteStream;
    if (cachedRemote != null) {
      _remoteVideo.srcObject = cachedRemote;
      if (mounted) {
        setState(() {
          debugPrint('[RoomScreen] Bound cached remote stream ✅');
        });
      }
    }

    // listen for remote stream and bind to remote renderer
    widget.rtcService.onRemoteStream = (stream) {
      debugPrint('[RoomScreen] Remote stream received ✅ - Stream ID: ${stream.id}');
      _remoteVideo.srcObject = stream;
      if (mounted) {
        setState(() {
          debugPrint('[RoomScreen] UI updated with remote stream ✅');
        });
      }
    };

    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _localVideo.dispose();
    _remoteVideo.dispose();
    super.dispose();
  }

  Future<void> _hangUp() async {
    await widget.rtcService.hangUp();
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const Home()),
      );
    }
  }

  void _toggleMic() {
    final s = _localVideo.srcObject;
    if (s != null) {
      for (final t in s.getAudioTracks()) {
        t.enabled = !t.enabled;
      }
      setState(() => isMicEnabled = !isMicEnabled);
    }
  }

  void _toggleWebcam() {
    final s = _localVideo.srcObject;
    if (s != null) {
      for (final t in s.getVideoTracks()) {
        t.enabled = !t.enabled;
      }
      setState(() => isWebcamEnabled = !isWebcamEnabled);
    }
  }

  void _forceRefreshRemote() {
    debugPrint('[RoomScreen] Force refreshing remote video...');
    if (_remoteVideo.srcObject != null) {
      final stream = _remoteVideo.srcObject;
      _remoteVideo.srcObject = null;
      Future.delayed(const Duration(milliseconds: 100), () {
        _remoteVideo.srcObject = stream;
        setState(() {
          debugPrint('[RoomScreen] Remote video refreshed ✅');
        });
      });
    } else {
      debugPrint('[RoomScreen] No remote stream to refresh');
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Debug info bar
            Container(
              padding: const EdgeInsets.all(8),
              color: Colors.black87,
              child: Row(
                children: [
                  Icon(
                    _remoteVideo.srcObject != null ? Icons.check_circle : Icons.error,
                    color: _remoteVideo.srcObject != null ? Colors.green : Colors.red,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _remoteVideo.srcObject != null 
                        ? 'Remote video connected' 
                        : 'Waiting for remote video...',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: VideoView(
                      _localVideo,
                      height: size.height,
                      isMirrored: true,
                    ),
                  ),
                  Expanded(
                    child: _remoteVideo.srcObject != null
                        ? VideoView(
                            _remoteVideo,
                            height: size.height,
                          )
                        : Container(
                            height: size.height,
                            color: Colors.black87,
                            child: const Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.videocam_off,
                                    color: Colors.white54,
                                    size: 64,
                                  ),
                                  SizedBox(height: 16),
                                  Text(
                                    'Waiting for remote video...',
                                    style: TextStyle(
                                      color: Colors.white54,
                                      fontSize: 16,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),
                ],
              ),
            ),
            MeetingActionBar(
              iconSize: size.width * 0.03,
              isMicEnabled: isMicEnabled,
              isWebcamEnabled: isWebcamEnabled,
              onCallEndButtonPressed: _hangUp,
              onMicButtonPressed: _toggleMic,
              onWebcamButtonPressed: _toggleWebcam,
            ),
            // Debug refresh button
            if (_remoteVideo.srcObject == null)
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: ElevatedButton(
                  onPressed: _forceRefreshRemote,
                  child: const Text('Refresh Remote Video'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
