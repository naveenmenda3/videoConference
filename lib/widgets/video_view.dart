import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

class VideoView extends StatelessWidget {
  final RTCVideoRenderer renderer;
  final bool isMirrored;
  final double? height;

  const VideoView(
      this.renderer, {
        Key? key,
        this.isMirrored = false,
        this.height,
      }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      child: RTCVideoView(
        renderer,
        mirror: isMirrored,
        objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover, // ✅ cover for full video fit
      ),
    );
  }
}
