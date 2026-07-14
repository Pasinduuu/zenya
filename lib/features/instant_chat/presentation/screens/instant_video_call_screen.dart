import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/theme/zenya_theme.dart';

class InstantVideoCallScreen extends StatefulWidget {
  const InstantVideoCallScreen({
    super.key,
    required this.channelName,
    required this.name,
  });

  final String channelName;
  final String name;

  @override
  State<InstantVideoCallScreen> createState() => _InstantVideoCallScreenState();
}

class _InstantVideoCallScreenState extends State<InstantVideoCallScreen> {
  static const String _appId = String.fromEnvironment('AGORA_APP_ID');

  late final RtcEngine _engine;

  bool _ready = false;
  bool _muted = false;
  int? _remoteUid;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    if (_appId.isEmpty) return;

    await [Permission.camera, Permission.microphone].request();

    _engine = createAgoraRtcEngine();

    await _engine.initialize(const RtcEngineContext(appId: _appId));

    _engine.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (_, __) {
          if (mounted) setState(() => _ready = true);
        },
        onUserJoined: (_, uid, __) {
          if (mounted) setState(() => _remoteUid = uid);
        },
        onUserOffline: (_, uid, __) {
          if (mounted && _remoteUid == uid) setState(() => _remoteUid = null);
        },
      ),
    );

    await _engine.enableVideo();
    await _engine.startPreview();

    await _engine.joinChannel(
      token: '',
      channelId: widget.channelName,
      uid: DateTime.now().millisecondsSinceEpoch.remainder(1000000),
      options: const ChannelMediaOptions(
        channelProfile: ChannelProfileType.channelProfileCommunication,
        clientRoleType: ClientRoleType.clientRoleBroadcaster,
      ),
    );
  }

  @override
  void dispose() {
    if (_appId.isNotEmpty) {
      _engine.leaveChannel();
      _engine.release();
    }
    super.dispose();
  }

  Future<void> _toggleMute() async {
    setState(() => _muted = !_muted);
    await _engine.muteLocalAudioStream(_muted);
  }

  Future<void> _switchCamera() async {
    await _engine.switchCamera();
  }

  @override
  Widget build(BuildContext context) {
    if (_appId.isEmpty) {
      return Scaffold(
        backgroundColor: ZenyaColors.background,
        appBar: AppBar(title: const Text('Video Chat')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Agora App ID is missing. Run with --dart-define=AGORA_APP_ID=your_app_id',
              textAlign: TextAlign.center,
              style: ZenyaText.muted,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: _remoteUid == null
                ? const Center(
                    child: Text(
                      'Waiting for the other user...',
                      style: TextStyle(color: Colors.white),
                    ),
                  )
                : AgoraVideoView(
                    controller: VideoViewController.remote(
                      rtcEngine: _engine,
                      canvas: VideoCanvas(uid: _remoteUid),
                      connection: RtcConnection(channelId: widget.channelName),
                    ),
                  ),
          ),
          Positioned(
            right: 16,
            top: 58,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SizedBox(
                width: 120,
                height: 170,
                child: _ready
                    ? AgoraVideoView(
                        controller: VideoViewController(
                          rtcEngine: _engine,
                          canvas: const VideoCanvas(uid: 0),
                        ),
                      )
                    : const ColoredBox(color: Colors.black26),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 34,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _CallButton(
                  icon: _muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                  onTap: _toggleMute,
                ),
                _CallButton(
                  icon: Icons.cameraswitch_rounded,
                  onTap: _switchCamera,
                ),
                _CallButton(
                  icon: Icons.call_end_rounded,
                  danger: true,
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CallButton extends StatelessWidget {
  const _CallButton({
    required this.icon,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return IconButton.filled(
      onPressed: onTap,
      style: IconButton.styleFrom(
        backgroundColor: danger ? ZenyaColors.danger : Colors.white24,
      ),
      icon: Icon(icon, color: Colors.white),
    );
  }
}
