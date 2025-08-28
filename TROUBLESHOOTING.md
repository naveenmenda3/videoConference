# Remote Video Troubleshooting Guide

## Issue: Remote video shows black screen

### Quick Fix Steps:

1. **Update Server IP Address**
   - Open `lib/constants/configurations.dart`
   - Change `signalingServerUrl` to your computer's IP address
   - Example: `"http://192.168.1.100:5000"`

2. **Start the Signaling Server**
   ```bash
   cd Video-App
   npm install
   node server.js
   ```

3. **Check Console Logs**
   - Look for these debug messages in Flutter console:
     - `✅ Socket connected to [your-ip]:5000`
     - `[RTCService] Creating room with ID: [room-id]`
     - `[RTCService] Remote stream received ✅`

### Common Issues & Solutions:

#### 1. **Signaling Server Not Running**
   - **Symptom**: "Socket disconnected" or connection errors
   - **Solution**: Start the Node.js server with `node server.js`

#### 2. **Wrong IP Address**
   - **Symptom**: Socket connection fails
   - **Solution**: 
     - Find your computer's IP: `ipconfig` (Windows) or `ifconfig` (Mac/Linux)
     - Update `signalingServerUrl` in `lib/constants/configurations.dart`

#### 3. **Firewall Blocking**
   - **Symptom**: Connection timeout
   - **Solution**: Allow port 5000 through your firewall

#### 4. **Network Issues**
   - **Symptom**: ICE connection fails
   - **Solution**: Try using TURN servers for NAT traversal

### Testing Steps:

1. **Test with Two Devices**
   - Device A: Create room
   - Device B: Join room with the generated ID
   - Both should see each other's video

2. **Check Debug Logs**
   - Look for these success messages:
     ```
     [RTCService] ICE connection established!
     [RoomScreen] Remote stream received ✅
     [RoomScreen] UI updated with remote stream ✅
     ```

3. **Manual Test**
   - If remote video still doesn't work, try pressing the camera button twice (as mentioned in README)

### Advanced Debugging:

1. **Enable Verbose Logging**
   - Add more debug prints in `rtc_service.dart`
   - Check browser console for WebRTC errors

2. **Test with Different Networks**
   - Try same network vs different networks
   - Some networks block WebRTC traffic

3. **Check STUN Server**
   - Current STUN server: `stun:stun.l.google.com:19302`
   - Try alternative STUN servers if needed

### Emergency Fix:
If nothing works, try this temporary fix in `room.dart`:
```dart
// Force refresh remote video
void _forceRefreshRemote() {
  if (_remoteVideo.srcObject != null) {
    final stream = _remoteVideo.srcObject;
    _remoteVideo.srcObject = null;
    Future.delayed(Duration(milliseconds: 100), () {
      _remoteVideo.srcObject = stream;
      setState(() {});
    });
  }
}
```

Call this method when the camera button is pressed twice. 