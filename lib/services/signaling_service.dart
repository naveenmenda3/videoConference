import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:flutter/foundation.dart';
import '../constants/configurations.dart';

class SignalingService {
  late IO.Socket socket;

  Future<void> connect() async {
    socket = IO.io(
      signalingServerUrl,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .build(),
    );

    socket.connect();

    socket.onConnect((_) {
      debugPrint("✅ Socket connected to $signalingServerUrl");
      // Test the connection
      socket.emit('test-connection', {'message': 'Hello from Flutter'});
    });
    socket.onDisconnect((_) => debugPrint("❌ Socket disconnected"));
    socket.onError((error) => debugPrint("❌ Socket error: $error"));
    
    // Listen for test response
    socket.on('test-response', (data) {
      debugPrint("✅ Signaling server test successful: ${data['message']}");
    });
  }
}
