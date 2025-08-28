import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;

class RTCService {
  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;
  String? _currentRoomId;
  final IO.Socket socket;

  /// Callback when a remote MediaStream is ready
  void Function(MediaStream stream)? onRemoteStream;

  RTCService(this.socket);

  MediaStream? get localStream => _localStream;
  MediaStream? get remoteStream => _remoteStream;

  Future<void> initLocalMedia() async {
    if (_localStream != null) return;

    _localStream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': {'facingMode': 'user'},
    });

    debugPrint('[RTCService] Local stream initialized ✅');
    await _createPeerConnection();
  }

  Future<void> _createPeerConnection() async {
    final pcConfig = {
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
      ],
    };

    debugPrint('[RTCService] Creating peer connection with config: $pcConfig');
    _peerConnection = await createPeerConnection(pcConfig);
    debugPrint('[RTCService] Peer connection created successfully ✅');

    // ---- Local tracks ----
    if (_localStream != null) {
      debugPrint('[RTCService] Adding local tracks to peer connection...');
      for (final track in _localStream!.getTracks()) {
        debugPrint('[RTCService] Adding track: ${track.kind}');
        await _peerConnection!.addTrack(track, _localStream!);
      }
      debugPrint('[RTCService] Local tracks added successfully ✅');
    } else {
      debugPrint('[RTCService] ⚠️ No local stream available');
    }

    // ---- Remote track ----
    _peerConnection!.onTrack = (event) {
      debugPrint('[RTCService] onTrack(kind=${event.track.kind}) - Streams count: ${event.streams.length}');
      if (event.streams.isNotEmpty) {
        final stream = event.streams.first;
        debugPrint('[RTCService] Remote stream received - ID: ${stream.id}, Tracks: ${stream.getTracks().length}');
        _remoteStream = stream;
        onRemoteStream?.call(stream);
      } else {
        debugPrint('[RTCService] ⚠️ No streams in onTrack event');
      }
    };

    // ---- Debug logs ----
    _peerConnection!.onIceConnectionState = (state) {
      debugPrint('[RTCService] ICE state: $state');
      if (state == RTCIceConnectionState.RTCIceConnectionStateConnected) {
        debugPrint('[RTCService] ✅ ICE connection established!');
      } else if (state == RTCIceConnectionState.RTCIceConnectionStateFailed) {
        debugPrint('[RTCService] ❌ ICE connection failed!');
      }
    };

    _peerConnection!.onConnectionState = (state) {
      debugPrint('[RTCService] Connection state: $state');
    };

    // ---- ICE candidate exchange ----
    _peerConnection!.onIceCandidate = (c) {
      if (_currentRoomId != null && c.candidate != null) {
        print('[RTCService] Sending ICE candidate to room: $_currentRoomId');
        socket.emit('ice-candidate', {
          'room': _currentRoomId,
          'candidate': {
            'candidate': c.candidate,
            'sdpMid': c.sdpMid,
            'sdpMLineIndex': c.sdpMLineIndex,
          },
        });
        print('[RTCService] ICE candidate sent ✅');
      }
    };


  }

  String _preferH264(String sdp) {
    try {
      final lines = sdp.split('\r\n');
      // Find m=video line index
      final mLineIndex = lines.indexWhere((l) => l.startsWith('m=video'));
      if (mLineIndex == -1) return sdp;

      // Collect rtpmap payloads and identify H264 payload ids
      final rtpmap = <String, String>{}; // payload -> codec
      for (final line in lines) {
        if (line.startsWith('a=rtpmap:')) {
          final parts = line.substring('a=rtpmap:'.length).split(' ');
          if (parts.length >= 2) {
            final payload = parts[0];
            final codec = parts[1].toUpperCase();
            rtpmap[payload] = codec;
          }
        }
      }
      final h264Payloads = rtpmap.entries
          .where((e) => e.value.startsWith('H264/'))
          .map((e) => e.key)
          .toList();
      if (h264Payloads.isEmpty) return sdp;

      // Reorder payloads on m=video line to put H264 first
      final mParts = lines[mLineIndex].split(' ');
      if (mParts.length > 3) {
        final header = mParts.sublist(0, 3); // m=video 9 UDP/TLS/RTP/SAVPF
        final payloads = mParts.sublist(3);
        final reordered = [
          ...payloads.where((p) => h264Payloads.contains(p)),
          ...payloads.where((p) => !h264Payloads.contains(p)),
        ];
        lines[mLineIndex] = [...header, ...reordered].join(' ');
        return lines.join('\r\n');
      }
      return sdp;
    } catch (_) {
      return sdp;
    }
  }


  Future<String> createRoom() async {
    await initLocalMedia();
    _currentRoomId = DateTime.now().millisecondsSinceEpoch.toString();
    print('[RTCService] Creating room with ID: $_currentRoomId (length: ${_currentRoomId!.length})');

    // Set up answer listener
    _setupAnswerListener();

    final offer = await _peerConnection!.createOffer();
    final mungedOffer = RTCSessionDescription(_preferH264(offer.sdp ?? ''), offer.type);
    await _peerConnection!.setLocalDescription(mungedOffer);

    final offerData = {
      'room': _currentRoomId,
      'offer': {'sdp': mungedOffer.sdp, 'type': mungedOffer.type},
    };
    print('[RTCService] Sending create-room with data: $offerData');
    socket.emit('create-room', offerData);

    print('[RTCService] Room creation offer sent ✅');
    return _currentRoomId!;
  }

  void _setupOfferListener() {
    print('[RTCService] Setting up offer listener...');
    socket.on('offer', (data) async {
      try {
        final roomFromEvent = data['room'];
        print('[RTCService] Received offer for room: $roomFromEvent');

        // Support both nested and flat payload shapes
        final dynamic offerObj = data['offer'] ?? data;
        final String? sdp = offerObj['sdp'] as String?;
        final String? type = offerObj['type'] as String?;

        if (sdp == null || type == null) {
          print('[RTCService] ⚠️ Offer payload missing sdp/type. Data: $data');
          return;
        }

        final offer = RTCSessionDescription(sdp, type);
        print('[RTCService] Setting remote description (offer)...');
        await _peerConnection!.setRemoteDescription(offer);
        print('[RTCService] Remote description set successfully ✅');

        print('[RTCService] Creating answer...');
        final rawAnswer = await _peerConnection!.createAnswer();
        final answer = RTCSessionDescription(_preferH264(rawAnswer.sdp ?? ''), rawAnswer.type);
        print('[RTCService] Answer created successfully ✅');
        print('[RTCService] Answer data: ${answer.sdp}');

        print('[RTCService] Setting local description (answer)...');
        await _peerConnection!.setLocalDescription(answer);
        print('[RTCService] Local description set successfully ✅');

        print('[RTCService] Sending answer to room: ${data['room']}');
        socket.emit('answer', {
          'room': roomFromEvent,
          'answer': {
            'sdp': answer.sdp,
            'type': answer.type,
          },
        });
        print('[RTCService] Answer sent successfully ✅');
      } catch (e) {
        print('[RTCService] Error processing offer: $e');
      }
    });

    // Accept answers sent in nested or flat format (creator side safety)
    socket.on('answer', (data) async {
      try {
        final roomFromEvent = data['room'];
        final dynamic answerObj = data['answer'] ?? data;
        final String? sdp = answerObj['sdp'] as String?;
        final String? type = answerObj['type'] as String?;
        print('[RTCService] Received answer for room: $roomFromEvent');

        if (sdp == null || type == null) {
          print('[RTCService] ⚠️ Answer payload missing sdp/type. Data: $data');
          return;
        }

        final answer = RTCSessionDescription(sdp, type);
        print('[RTCService] Setting remote description (answer)...');
        await _peerConnection!.setRemoteDescription(answer);
        print('[RTCService] Remote description (answer) set successfully ✅');
      } catch (e) {
        print('[RTCService] Error processing answer: $e');
      }
    });

    // Listen for both legacy 'candidate' and 'ice-candidate' events and normalize
    void handleCandidate(dynamic data) async {
      try {
        final roomFromEvent = data['room'];
        final dynamic candObj = data['candidate'] ?? data;
        final String? candidateStr = candObj['candidate'] as String? ?? data['candidate'] as String?;
        final String? sdpMid = candObj['sdpMid'] as String? ?? data['sdpMid'] as String?;
        final int? sdpMLineIndex = (candObj['sdpMLineIndex'] ?? data['sdpMLineIndex']) as int?;

        if (candidateStr == null) {
          print('[RTCService] ⚠️ ICE candidate payload missing candidate. Data: $data');
          return;
        }

        print('[RTCService] Received ICE candidate for room: $roomFromEvent');
        final cand = RTCIceCandidate(candidateStr, sdpMid, sdpMLineIndex);
        await _peerConnection!.addCandidate(cand);
        print('[RTCService] ICE candidate added successfully ✅');
      } catch (e) {
        print('[RTCService] Error adding ICE candidate: $e');
      }
    }

    socket.on('ice-candidate', handleCandidate);
    socket.on('candidate', handleCandidate);

    print('[RTCService] Offer listener setup complete ✅');
  }

  void _setupAnswerListener() {
    print('[RTCService] Setting up answer listener for room: $_currentRoomId');

    socket.on('answer', (data) async {
      try {
        final roomFromEvent = data['room'];
        final dynamic answerObj = data['answer'] ?? data;
        final String? sdp = answerObj['sdp'] as String?;
        final String? type = answerObj['type'] as String?;
        print('[RTCService] Received answer for room: $roomFromEvent, current room: $_currentRoomId');

        if (roomFromEvent != _currentRoomId) {
          print('[RTCService] ⚠️ Room ID mismatch: received $roomFromEvent, expected $_currentRoomId');
          return;
        }
        if (sdp == null || type == null) {
          print('[RTCService] ⚠️ Answer payload missing sdp/type. Data: $data');
          return;
        }

        final answer = RTCSessionDescription(sdp, type);
        print('[RTCService] Setting remote description from answer...');
        await _peerConnection!.setRemoteDescription(answer);
        print('[RTCService] ✅ Remote description set successfully');
      } catch (e) {
        print('[RTCService] ❌ Error handling answer: $e');
      }
    });

    // Also accept both candidate event names on creator side
    void handleCandidateCreator(dynamic data) async {
      try {
        final roomFromEvent = data['room'];
        if (roomFromEvent != _currentRoomId) return;
        final dynamic candObj = data['candidate'] ?? data;
        final String? candidateStr = candObj['candidate'] as String? ?? data['candidate'] as String?;
        final String? sdpMid = candObj['sdpMid'] as String? ?? data['sdpMid'] as String?;
        final int? sdpMLineIndex = (candObj['sdpMLineIndex'] ?? data['sdpMLineIndex']) as int?;

        if (candidateStr == null) {
          print('[RTCService] ⚠️ ICE candidate payload missing candidate. Data: $data');
          return;
        }

        print('[RTCService] Received ICE candidate for room: $roomFromEvent, current room: $_currentRoomId');
        final cand = RTCIceCandidate(candidateStr, sdpMid, sdpMLineIndex);
        await _peerConnection!.addCandidate(cand);
        print('[RTCService] ✅ ICE candidate added successfully');
      } catch (e) {
        print('[RTCService] ❌ Error handling ICE candidate: $e');
      }
    }

    socket.on('ice-candidate', handleCandidateCreator);
    socket.on('candidate', handleCandidateCreator);

    print('[RTCService] Answer listener setup complete ✅');
  }

  Future<void> joinRoom(String roomId) async {
    try {
      await initLocalMedia();
      _currentRoomId = roomId;
      print('[RTCService] Joining room with ID: $roomId (length: ${roomId.length})');
      
      // Set up offer listener BEFORE sending join request to avoid timing issues
      _setupOfferListener();
      
      // Send join room request
      final data = {'room': roomId};
      print('[RTCService] Sending join-room with data: $data');
      socket.emit('join-room', data);
      print('[RTCService] Join room request sent ✅');
      
    } catch (e) {
      print('[RTCService] Error joining room: $e');
      rethrow;
    }
  }

  Future<void> hangUp() async {
    try {
      _localStream?.getTracks().forEach((t) => t.stop());
      await _localStream?.dispose();
    } catch (_) {}
    _localStream = null;
    _remoteStream = null;

    try {
      await _peerConnection?.close();
    } catch (_) {}
    _peerConnection = null;

    if (_currentRoomId != null) {
      socket.emit('leave-room', {'room': _currentRoomId});
    }
    _currentRoomId = null;
  }
}
