import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:permission_handler/permission_handler.dart';

/// Which live session this phone is currently in. One at a time: the
/// controller is an app-level singleton so a session survives navigating
/// away from its screen (the shell shows a calm pill to get back).
enum LiveKind {
  supportUser, // user sharing screen + voice with admin
  supportAdmin, // admin watching a user's screen + voice
  demoAdmin, // admin sharing screen + voice to everyone
  demoWatch, // user watching the demo (subscribe only)
  groupUser, // user in group call (mic only when admin allows)
  groupAdmin, // admin hosting the group call
  call, // 1-1 audio/video call (either side)
}

enum LiveConnState { idle, connecting, connected, reconnecting }

/// Thrown when a second live session is started while one is running.
class LiveBusyException implements Exception {
  const LiveBusyException();
  @override
  String toString() => 'Another live session is already active.';
}

/// What actually got published after [LiveController.connect], so the
/// screen can tell the user plainly (e.g. mic permission denied but
/// screen share is on).
class LiveConnectResult {
  final bool micOn;
  final bool cameraOn;
  final bool screenOn;
  final bool micPermissionDenied;
  final bool cameraPermissionDenied;
  final bool screenConsentDenied;

  const LiveConnectResult({
    this.micOn = false,
    this.cameraOn = false,
    this.screenOn = false,
    this.micPermissionDenied = false,
    this.cameraPermissionDenied = false,
    this.screenConsentDenied = false,
  });
}

/// App-level live session holder (LiveKit room + Android foreground
/// service + permissions).
///
/// Rules baked in here:
///  * Screen share order on Android (livekit_client README): system
///    consent dialog (`Helper.requestCapturePermission`) FIRST, then the
///    mediaProjection foreground service, then publish. Starting the
///    service before consent throws on Android 14.
///  * Mic/camera are requested only when a session that needs them
///    starts; denial degrades gracefully (session continues without
///    that track) instead of failing the whole session.
///  * The foreground service (visible notification + End button) runs
///    whenever this phone publishes mic/screen, so a session can never
///    run invisibly in the background.
///  * Group-call users publish nothing until the server grants publish
///    permission; when it arrives the mic turns on automatically, and
///    when it is revoked the mic turns off.
class LiveController extends ChangeNotifier {
  LiveController._() {
    _fgsChannel.setMethodCallHandler((call) async {
      if (call.method == 'onEndRequested') {
        // End tapped on the foreground-service notification.
        await requestEnd();
      }
      return null;
    });
  }

  static final LiveController instance = LiveController._();

  static const MethodChannel _fgsChannel = MethodChannel('cart3r/live_fgs');

  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _listener;

  LiveKind? _kind;
  String? _sessionId;
  String? _peerName;
  bool _video = false;
  LiveConnState _connState = LiveConnState.idle;
  DateTime? _startedAt;
  bool _ending = false;
  bool _fgsRunning = false;
  bool _speakerOn = true;
  lk.CameraPosition _cameraPosition = lk.CameraPosition.front;

  /// Server-side end for this session (set by the screen that started
  /// it). Used by the pill / notification End button so ending from
  /// anywhere also ends it on the server. Null = leaving locally is
  /// enough (watching demo/group).
  Future<void> Function()? _endAction;

  /// Rebuilds the screen for this session (pill tap).
  WidgetBuilder? _reopenBuilder;

  String? _fgsTitle;
  String? _fgsBody;
  String? _fgsEndLabel;

  // ------------------------------------------------------------ getters
  bool get isActive => _room != null && _kind != null;
  LiveKind? get kind => _kind;
  String? get sessionId => _sessionId;
  String? get peerName => _peerName;
  bool get isVideoCall => _video;
  LiveConnState get connState => _connState;
  bool get isReconnecting => _connState == LiveConnState.reconnecting;
  DateTime? get startedAt => _startedAt;
  bool get speakerOn => _speakerOn;
  WidgetBuilder? get reopenBuilder => _reopenBuilder;
  lk.Room? get room => _room;

  lk.LocalParticipant? get localParticipant => _room?.localParticipant;

  List<lk.RemoteParticipant> get remoteParticipants =>
      _room?.remoteParticipants.values.toList() ?? const [];

  bool get hasRemote => remoteParticipants.isNotEmpty;

  bool get micOn => localParticipant?.isMicrophoneEnabled() ?? false;
  bool get cameraOn => localParticipant?.isCameraEnabled() ?? false;
  bool get screenOn => localParticipant?.isScreenShareEnabled() ?? false;

  /// Server-granted publish permission (group call speak gate).
  bool get canPublish => localParticipant?.permissions.canPublish ?? false;

  bool get canSpeak {
    final perms = localParticipant?.permissions;
    if (perms == null || !perms.canPublish) return false;
    // canPublishSources holds the proto TrackSource enum in this SDK
    // version; compare by name instead of importing proto types.
    return perms.canPublishSources.isEmpty ||
        perms.canPublishSources.any((source) => source.name == 'MICROPHONE');
  }

  bool isSpeaking(lk.Participant participant) => participant.isSpeaking;

  /// First remote video track (screen share preferred when [preferScreen]),
  /// or null while nothing is being shared / subscribed yet.
  lk.VideoTrack? remoteVideoTrack({bool preferScreen = true}) {
    lk.VideoTrack? fallback;
    for (final participant in remoteParticipants) {
      for (final pub in participant.videoTrackPublications) {
        final track = pub.track;
        if (track == null || pub.muted) continue;
        if (preferScreen && pub.source == lk.TrackSource.screenShareVideo) {
          return track;
        }
        if (!preferScreen && pub.source == lk.TrackSource.camera) {
          return track;
        }
        fallback ??= track;
      }
    }
    return fallback;
  }

  /// Remote video track of one participant (group-call tiles).
  lk.VideoTrack? remoteVideoTrackOf(lk.RemoteParticipant participant) {
    for (final pub in participant.videoTrackPublications) {
      final track = pub.track;
      if (track != null && !pub.muted) return track;
    }
    return null;
  }

  lk.VideoTrack? localVideoTrack(
      [lk.TrackSource source = lk.TrackSource.camera]) {
    final pub = localParticipant?.getTrackPublicationBySource(source);
    final track = pub?.track;
    return track is lk.VideoTrack ? track as lk.VideoTrack : null;
  }

  // --------------------------------------------------------- permissions
  Future<bool> requestMicPermission() async {
    try {
      final status = await Permission.microphone.request();
      return status.isGranted || status.isLimited;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestCameraPermission() async {
    try {
      final status = await Permission.camera.request();
      return status.isGranted || status.isLimited;
    } catch (_) {
      return false;
    }
  }

  /// Android system screen-capture consent dialog. Must run BEFORE the
  /// foreground service starts and before publishing the screen track
  /// (livekit_client README, Android screen sharing).
  Future<bool> requestScreenConsent() async {
    if (!Platform.isAndroid) return true;
    try {
      return await rtc.Helper.requestCapturePermission();
    } catch (_) {
      return false;
    }
  }

  // ------------------------------------------------------------- connect
  /// Connects to a LiveKit room and publishes the requested tracks.
  /// Reconnecting to the same kind+session is a no-op; starting a
  /// different session while one is active throws [LiveBusyException].
  Future<LiveConnectResult> connect({
    required LiveKind kind,
    required String url,
    required String token,
    String? sessionId,
    String? peerName,
    bool video = false,
    bool publishMic = false,
    bool publishCamera = false,
    bool publishScreen = false,
    bool screenConsentGranted = false,
    String? fgsTitle,
    String? fgsBody,
    String? fgsEndLabel,
    Future<void> Function()? endAction,
    WidgetBuilder? reopenBuilder,
  }) async {
    if (isActive) {
      if (_kind == kind && sessionId != null && _sessionId == sessionId) {
        return LiveConnectResult(
            micOn: micOn, cameraOn: cameraOn, screenOn: screenOn);
      }
      throw const LiveBusyException();
    }

    _kind = kind;
    _sessionId = sessionId;
    _peerName = peerName;
    _video = video;
    _endAction = endAction;
    _reopenBuilder = reopenBuilder;
    _fgsTitle = fgsTitle;
    _fgsBody = fgsBody;
    _fgsEndLabel = fgsEndLabel;
    _connState = LiveConnState.connecting;
    _startedAt = DateTime.now();
    // Speaker for demo/group/video; earpiece for a plain audio call.
    _speakerOn = kind != LiveKind.call || video;
    notifyListeners();

    var micDenied = false;
    var cameraDenied = false;
    var screenDenied = false;
    var wantMic = publishMic;
    var wantCamera = publishCamera;
    var wantScreen = publishScreen;

    try {
      // Permissions first, while the explanation is still on screen.
      if (wantMic && !await requestMicPermission()) {
        wantMic = false;
        micDenied = true;
      }
      if (wantCamera && !await requestCameraPermission()) {
        wantCamera = false;
        cameraDenied = true;
      }
      if (wantScreen && !screenConsentGranted) {
        if (!await requestScreenConsent()) {
          wantScreen = false;
          screenDenied = true;
        }
      }

      final room = lk.Room(
        roomOptions: const lk.RoomOptions(
          adaptiveStream: true,
          dynacast: true,
        ),
      );
      _room = room;
      _attachListener(room);
      await room.connect(url, token);
      _connState = LiveConnState.connected;
      notifyListeners();

      // Foreground service BEFORE publishing screen/mic, so the visible
      // notification is up before anything leaves the phone. Types are
      // honest: mediaProjection only with consent in hand, microphone
      // only with RECORD_AUDIO granted (Android 14 enforces both).
      if (wantScreen || wantMic) {
        await _startFgs(screen: wantScreen, mic: wantMic);
      }

      final local = room.localParticipant;
      if (local != null) {
        if (wantScreen) {
          try {
            await local.setScreenShareEnabled(true);
          } catch (_) {
            screenDenied = true;
          }
        }
        if (wantMic) {
          try {
            await local.setMicrophoneEnabled(true);
          } catch (_) {
            micDenied = true;
          }
        }
        if (wantCamera) {
          try {
            await local.setCameraEnabled(true);
          } catch (_) {
            cameraDenied = true;
          }
        }
      }
      if (wantScreen && !screenOn && micOn) {
        // Screen publish failed: the notification must not claim
        // screen sharing. Restart the service as microphone-only.
        await _startFgs(screen: false, mic: true);
      }
      unawaited(_applySpeaker());
      notifyListeners();
      return LiveConnectResult(
        micOn: micOn,
        cameraOn: cameraOn,
        screenOn: screenOn,
        micPermissionDenied: micDenied,
        cameraPermissionDenied: cameraDenied,
        screenConsentDenied: screenDenied,
      );
    } catch (_) {
      await endLocal();
      rethrow;
    }
  }

  void _attachListener(lk.Room room) {
    _listener = room.createListener();
    _listener!.listen((event) {
      if (_room != room) return;
      switch (event) {
        case lk.RoomReconnectingEvent():
          _connState = LiveConnState.reconnecting;
        case lk.RoomReconnectedEvent():
          _connState = LiveConnState.connected;
        case lk.RoomDisconnectedEvent():
          // Server ended it / kicked / network gave up. Clean up so the
          // pill and screens reflect reality; screens listening to this
          // controller show a plain "session ended" message.
          if (!_ending) {
            unawaited(endLocal());
            return;
          }
        case lk.ParticipantPermissionsUpdatedEvent():
          unawaited(_onPermissionsChanged());
        default:
          break;
      }
      notifyListeners();
    });
  }

  /// Group-call speak gate: admin allowed -> mic on (asking for the mic
  /// permission then if needed); admin revoked -> mic off.
  Future<void> _onPermissionsChanged() async {
    if (_kind != LiveKind.groupUser) return;
    final local = localParticipant;
    if (local == null) return;
    if (canSpeak && !micOn) {
      if (await requestMicPermission()) {
        await _startFgs(screen: false, mic: true);
        try {
          await local.setMicrophoneEnabled(true);
        } catch (_) {
          // Server permission may have flipped again; toggle stays.
        }
      }
    } else if (!canSpeak && micOn) {
      try {
        await local.setMicrophoneEnabled(false);
      } catch (_) {
        // Already unpublished by the server.
      }
    }
    notifyListeners();
  }

  // -------------------------------------------------------------- toggles
  Future<bool> toggleMic() async {
    final local = localParticipant;
    if (local == null) return false;
    if (micOn) {
      await local.setMicrophoneEnabled(false);
      notifyListeners();
      return true;
    }
    if (!await requestMicPermission()) return false;
    await _startFgs(screen: screenOn, mic: true);
    try {
      await local.setMicrophoneEnabled(true);
    } catch (_) {
      return false;
    }
    notifyListeners();
    return true;
  }

  Future<bool> toggleCamera() async {
    final local = localParticipant;
    if (local == null) return false;
    if (cameraOn) {
      await local.setCameraEnabled(false);
      notifyListeners();
      return true;
    }
    if (!await requestCameraPermission()) return false;
    try {
      await local.setCameraEnabled(true);
    } catch (_) {
      return false;
    }
    notifyListeners();
    return true;
  }

  /// Screen share on/off mid-session (demo/group admin). Turning it on
  /// runs the same consent -> foreground service -> publish order.
  Future<bool> toggleScreen() async {
    final local = localParticipant;
    if (local == null) return false;
    if (screenOn) {
      await local.setScreenShareEnabled(false);
      notifyListeners();
      return true;
    }
    if (!await requestScreenConsent()) return false;
    await _startFgs(screen: true, mic: micOn);
    try {
      await local.setScreenShareEnabled(true);
    } catch (_) {
      if (micOn) await _startFgs(screen: false, mic: true);
      return false;
    }
    notifyListeners();
    return true;
  }

  Future<void> flipCamera() async {
    final track = localVideoTrack();
    if (track is! lk.LocalVideoTrack) return;
    _cameraPosition = _cameraPosition == lk.CameraPosition.front
        ? lk.CameraPosition.back
        : lk.CameraPosition.front;
    try {
      await track.setCameraPosition(_cameraPosition);
    } catch (_) {
      // Flip is best-effort; the call continues on the current camera.
    }
    notifyListeners();
  }

  Future<void> toggleSpeaker() async {
    _speakerOn = !_speakerOn;
    await _applySpeaker();
    notifyListeners();
  }

  Future<void> _applySpeaker() async {
    try {
      await lk.Hardware.instance.setSpeakerphoneOn(_speakerOn);
    } catch (_) {
      // Audio routing stays wherever Android put it.
    }
  }

  // ------------------------------------------------------------------ end
  /// End from anywhere (pill, notification, screen button): run the
  /// server-side end first, then disconnect locally. Server failure
  /// never traps the user in a session — local disconnect still runs.
  Future<void> requestEnd() async {
    if (!isActive || _ending) return;
    _ending = true;
    try {
      final action = _endAction;
      if (action != null) {
        try {
          await action().timeout(const Duration(seconds: 8));
        } catch (_) {
          // Server unreachable: still end locally, right now.
        }
      }
    } finally {
      _ending = false;
      await endLocal();
    }
  }

  /// Leave the room locally without ending the session on the server
  /// (admin leaving a support session to rejoin later, watcher leaving
  /// demo/group, logout cleanup).
  Future<void> endLocal() async {
    final room = _room;
    final listener = _listener;
    _room = null;
    _listener = null;
    _kind = null;
    _sessionId = null;
    _peerName = null;
    _video = false;
    _endAction = null;
    _reopenBuilder = null;
    _connState = LiveConnState.idle;
    _startedAt = null;
    await _stopFgs();
    notifyListeners();
    try {
      await listener?.dispose();
    } catch (_) {
      // Listener already gone.
    }
    try {
      await room?.disconnect();
    } catch (_) {
      // Already disconnected.
    }
    try {
      await room?.dispose();
    } catch (_) {
      // Already disposed.
    }
  }

  // ---------------------------------------------------- foreground service
  Future<void> _startFgs({required bool screen, required bool mic}) async {
    if (!Platform.isAndroid) return;
    final types = [
      if (screen) 'mediaProjection',
      if (mic) 'microphone',
    ].join('|');
    if (types.isEmpty) return;
    try {
      final ok = await _fgsChannel.invokeMethod<bool>('start', {
        'title': _fgsTitle ?? 'Support চলছে / Support active',
        'body': _fgsBody ??
            'লাইভ সেশন চলছে — শেষ করতে End চাপুন। / Live session is on — tap End to finish.',
        'endLabel': _fgsEndLabel ?? 'End',
        'types': types,
      });
      _fgsRunning = ok ?? false;
    } catch (_) {
      // Service failed to start (rare OEM restriction): the session
      // still works while the app is in the foreground.
      _fgsRunning = false;
    }
  }

  Future<void> _stopFgs() async {
    if (!Platform.isAndroid || !_fgsRunning) return;
    _fgsRunning = false;
    try {
      await _fgsChannel.invokeMethod<bool>('stop');
    } catch (_) {
      // Service already stopped.
    }
  }
}
