import '../l10n/app_strings.dart';
import '../models/json_num.dart';
import '../services/api_service.dart';

/// Typed wrappers for the live (LiveKit) endpoints, v1.3.0.
///
/// Contract (backend is the source of truth for who may publish what;
/// the LiveKit token it returns encodes those permissions):
///   GET  /live/status            demo/group active, incoming call, my support
///   POST /live/support/start     -> {session, token, url}
///   POST /live/support/:id/end
///   GET  /live/demo              -> {active, event?, token?, url?} (watch)
///   GET  /live/group             -> {active, event?, token?, url?} (join)
///   POST /live/call {userId, video} -> {call, token, url} (any user)
///   GET  /live/call/incoming     -> {call|null}
///   POST /live/call/:id/accept   -> {call, token, url}
///   POST /live/call/:id/decline | /end
///   GET  /live/call/:id          -> {call:{id,status,video,...}}
///   GET  /live/call/history      -> {calls:[{id,other,direction,
///          video,status,createdAt,answeredAt,endedAt,durationSec}]}
///   GET  /admin/live/support     -> {sessions:[...]}
///   POST /admin/live/support/:id/join -> {session, token, url}
///   POST /admin/live/support/:id/end
///   POST /admin/live/demo/start  -> {event, token, url}; POST .../demo/end
///   GET  /admin/live/demo        -> {active, event?, token?, url?}
///   POST /admin/live/group/start|end; GET /admin/live/group
///   GET  /admin/live/group/participants -> {participants:[...]}
///   POST /admin/live/group/speak {userId, allow} or {all:true, allow}
///   POST /admin/live/call {userId, video} -> {call, token, url}
///
/// All parsing is defensive (ids may arrive as int, BIGINT string, or
/// UUID string) because a cast throw here would break a live session.

String? _str(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

bool _bool(Object? v) => v == true || v == 'true' || v == 1;

DateTime? _date(Object? v) =>
    v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

Map<String, dynamic>? _map(Object? v) =>
    v is Map ? v.cast<String, dynamic>() : null;

/// An incoming 1-1 call (GET /live/status or GET /live/call/incoming).
/// The caller may be the admin or any other user (user-to-user calls,
/// v1.3.0): [callerName] is who is calling, whoever they are.
class IncomingCall {
  final String id;
  final String? callerId;
  final String callerName;
  final bool video;
  final DateTime? createdAt;

  const IncomingCall({
    required this.id,
    this.callerId,
    required this.callerName,
    required this.video,
    this.createdAt,
  });

  factory IncomingCall.fromJson(Map<String, dynamic> json) => IncomingCall(
        id: _str(json['id']) ?? '',
        callerId: _str(json['callerId'] ?? json['caller_id']),
        callerName: _str(json['callerName'] ??
                json['caller_name'] ??
                json['adminName'] ??
                json['admin_name'] ??
                json['name']) ??
            'Admin',
        video: _bool(json['video']),
        createdAt: _date(json['createdAt'] ?? json['created_at']),
      );
}

/// My current support session reference from GET /live/status.
class LiveSupportRef {
  final String id;
  final String status;
  const LiveSupportRef({required this.id, required this.status});

  factory LiveSupportRef.fromJson(Map<String, dynamic> json) => LiveSupportRef(
        id: _str(json['id']) ?? '',
        status: _str(json['status']) ?? '',
      );
}

/// GET /live/status — polled by the shell (~6s) while logged in.
class LiveStatus {
  final bool demoActive;
  final String? demoEventId;
  final bool groupActive;
  final String? groupEventId;
  final IncomingCall? incomingCall;
  final LiveSupportRef? support;

  const LiveStatus({
    this.demoActive = false,
    this.demoEventId,
    this.groupActive = false,
    this.groupEventId,
    this.incomingCall,
    this.support,
  });

  factory LiveStatus.fromJson(Map<String, dynamic> json) {
    final demo = _map(json['demo']);
    final group = _map(json['group']);
    final incoming = _map(json['incomingCall'] ?? json['incoming_call']);
    final support = _map(json['support']);
    return LiveStatus(
      demoActive: _bool(demo?['active']),
      demoEventId: _str(demo?['eventId'] ?? demo?['event_id'] ?? demo?['id']),
      groupActive: _bool(group?['active']),
      groupEventId:
          _str(group?['eventId'] ?? group?['event_id'] ?? group?['id']),
      incomingCall: incoming == null ? null : IncomingCall.fromJson(incoming),
      support: support == null ? null : LiveSupportRef.fromJson(support),
    );
  }
}

/// A LiveKit join grant: connect to [url] with [token]. [id] is the
/// support-session / event / call id when the server sent one.
class LiveJoin {
  final String token;
  final String url;
  final String? id;
  final String? status;
  final bool active;

  const LiveJoin({
    required this.token,
    required this.url,
    this.id,
    this.status,
    this.active = true,
  });

  bool get hasGrant => token.isNotEmpty && url.isNotEmpty;

  /// Parses {session|event|call: {...}, token, url} and the
  /// {active, event?, token?, url?} watch/join shape.
  factory LiveJoin.fromJson(Map<String, dynamic> json) {
    final inner =
        _map(json['session']) ?? _map(json['event']) ?? _map(json['call']);
    return LiveJoin(
      token: _str(json['token']) ?? '',
      url: _str(json['url']) ?? '',
      id: _str(inner?['id'] ?? json['id']),
      status: _str(inner?['status'] ?? json['status']),
      active: json.containsKey('active') ? _bool(json['active']) : true,
    );
  }
}

/// One support session row for the admin list.
class SupportSession {
  final String id;
  final String userId;
  final String userName;
  final int? userNo;
  final String status;
  final DateTime? createdAt;
  final DateTime? startedAt;

  const SupportSession({
    required this.id,
    required this.userId,
    required this.userName,
    this.userNo,
    required this.status,
    this.createdAt,
    this.startedAt,
  });

  bool get isWaiting =>
      status == 'waiting' || status == 'pending' || status == 'open';
  bool get isActive => status == 'active' || status == 'joined';

  factory SupportSession.fromJson(Map<String, dynamic> json) => SupportSession(
        id: _str(json['id']) ?? '',
        userId: _str(json['userId'] ?? json['user_id']) ?? '',
        userName: _str(json['userName'] ?? json['user_name']) ?? '',
        userNo: toIntOrNull(json['userNo'] ?? json['user_no']),
        status: _str(json['status']) ?? '',
        createdAt: _date(json['createdAt'] ?? json['created_at']),
        startedAt: _date(json['startedAt'] ?? json['started_at']),
      );
}

/// One participant in the admin group-call list. [userId] is what the
/// speak endpoint wants; when the server does not send it separately we
/// fall back to the LiveKit [identity] (the backend issues identities
/// from user ids).
class GroupParticipant {
  final String identity;
  final String userId;
  final String name;
  final bool canPublish;
  final bool isSpeaking;

  const GroupParticipant({
    required this.identity,
    required this.userId,
    required this.name,
    required this.canPublish,
    required this.isSpeaking,
  });

  factory GroupParticipant.fromJson(Map<String, dynamic> json) {
    final identity = _str(json['identity']) ?? '';
    return GroupParticipant(
      identity: identity,
      userId: _str(json['userId'] ?? json['user_id']) ?? identity,
      name: _str(json['name']) ?? '',
      canPublish: _bool(json['canPublish'] ?? json['can_publish']),
      isSpeaking: _bool(json['isSpeaking'] ?? json['is_speaking']),
    );
  }
}

/// 1-1 call state (GET /live/call/:id), polled by the caller while
/// ringing and by both sides while in the call.
class CallInfo {
  final String id;
  final String status;
  final bool video;
  final String? adminName;
  final String? userName;
  final String? callerId;
  final String? calleeId;
  final String? callerName;
  final String? calleeName;
  final DateTime? createdAt;
  final DateTime? answeredAt;

  const CallInfo({
    required this.id,
    required this.status,
    required this.video,
    this.adminName,
    this.userName,
    this.callerId,
    this.calleeId,
    this.callerName,
    this.calleeName,
    this.createdAt,
    this.answeredAt,
  });

  bool get isRinging =>
      status == 'ringing' || status == 'pending' || status == 'calling';
  bool get isEnded =>
      status == 'ended' ||
      status == 'declined' ||
      status == 'missed' ||
      status == 'cancelled' ||
      status == 'canceled';

  factory CallInfo.fromJson(Map<String, dynamic> json) => CallInfo(
        id: _str(json['id']) ?? '',
        status: _str(json['status']) ?? '',
        video: _bool(json['video']),
        adminName: _str(json['adminName'] ?? json['admin_name']),
        userName: _str(json['userName'] ?? json['user_name']),
        callerId: _str(json['callerId'] ?? json['caller_id']),
        calleeId: _str(json['calleeId'] ?? json['callee_id']),
        callerName: _str(json['callerName'] ?? json['caller_name']),
        calleeName: _str(json['calleeName'] ?? json['callee_name']),
        createdAt: _date(json['createdAt'] ?? json['created_at']),
        answeredAt: _date(json['answeredAt'] ?? json['answered_at']),
      );
}

/// The other person in a call-history row (id/name/userNo/avatar only).
class CallPeer {
  final String id;
  final String name;
  final int? userNo;
  final String? avatarData;
  const CallPeer(
      {required this.id, required this.name, this.userNo, this.avatarData});

  factory CallPeer.fromJson(Map<String, dynamic> json) => CallPeer(
        id: _str(json['id'] ?? json['userId']) ?? '',
        name: _str(json['name']) ?? '',
        userNo: toIntOrNull(json['userNo'] ?? json['user_no']),
        avatarData: _str(json['avatarData'] ?? json['avatar_data']),
      );
}

/// One row of GET /live/call/history (Messenger → Calls segment).
class CallHistoryEntry {
  final String id;
  final CallPeer other;

  /// 'outgoing' (I called) | 'incoming' (they called me).
  final String direction;
  final bool video;

  /// ended | declined | missed | cancelled | ringing …
  final String status;
  final DateTime? createdAt;
  final DateTime? answeredAt;
  final DateTime? endedAt;
  final int durationSec;

  const CallHistoryEntry({
    required this.id,
    required this.other,
    required this.direction,
    required this.video,
    required this.status,
    this.createdAt,
    this.answeredAt,
    this.endedAt,
    this.durationSec = 0,
  });

  bool get isOutgoing => direction == 'outgoing';
  bool get wasAnswered => answeredAt != null || durationSec > 0;

  factory CallHistoryEntry.fromJson(Map<String, dynamic> json) {
    final other = _map(json['other'] ?? json['peer'] ?? json['user']);
    return CallHistoryEntry(
      id: _str(json['id']) ?? '',
      other: other == null
          ? const CallPeer(id: '', name: '')
          : CallPeer.fromJson(other),
      direction: _str(json['direction']) ?? 'incoming',
      video: _bool(json['video']),
      status: _str(json['status']) ?? '',
      createdAt: _date(json['createdAt'] ?? json['created_at']),
      answeredAt: _date(json['answeredAt'] ?? json['answered_at']),
      endedAt: _date(json['endedAt'] ?? json['ended_at']),
      durationSec:
          toIntOrNull(json['durationSec'] ?? json['duration_sec']) ?? 0,
    );
  }
}

/// Friendly BN/EN text for a live API failure. A 503 means the server
/// has no LiveKit keys configured yet — say that plainly instead of
/// showing a raw server error.
String liveErrorMessage(Object error, LanguageController lang) {
  if (error is ApiException) {
    if (error.statusCode == 503) {
      return lang.t(
        'লাইভ সার্ভিস এখনো চালু হয়নি। একটু পরে আবার চেষ্টা করুন।',
        'The live service is not switched on yet. Please try again later.',
      );
    }
    return error.message;
  }
  return lang.t(
    'লাইভে যোগ দেওয়া যায়নি। ইন্টারনেট চেক করে আবার চেষ্টা করুন।',
    'Could not join live. Check your internet and try again.',
  );
}

/// All live endpoints, grouped. Construct with the shared [ApiService]
/// (its JWT is injected by AuthProvider as usual).
class LiveApi {
  LiveApi(this._api);
  final ApiService _api;

  // ------------------------------------------------------------ status
  Future<LiveStatus> status() async =>
      LiveStatus.fromJson(await _api.getMap('/live/status'));

  // ------------------------------------------------------- user support
  Future<LiveJoin> startSupport() async =>
      LiveJoin.fromJson(await _api.postMap('/live/support/start'));

  Future<void> endSupport(String sessionId) =>
      _api.postMap('/live/support/$sessionId/end');

  // ------------------------------------------------------------ watch
  /// Subscribe-only grant for the admin's Live Demo (active=false when
  /// no demo is running).
  Future<LiveJoin> demo() async =>
      LiveJoin.fromJson(await _api.getMap('/live/demo'));

  /// Join grant for the Group Call (mic stays off until admin allows).
  Future<LiveJoin> group() async =>
      LiveJoin.fromJson(await _api.getMap('/live/group'));

  // ------------------------------------------------------------- calls
  /// Start a 1-1 audio/video call to any user (user-to-user, v1.3.0).
  /// The admin's call buttons may keep using [adminCall]; both land in
  /// the same call flow. A blocked pair answers 403.
  Future<LiveJoin> callUser(String userId, {required bool video}) async =>
      LiveJoin.fromJson(
          await _api.postMap('/live/call', {'userId': userId, 'video': video}));

  Future<IncomingCall?> incomingCall() async {
    final data = await _api.getMap('/live/call/incoming');
    final call = _map(data['call']);
    return call == null ? null : IncomingCall.fromJson(call);
  }

  Future<LiveJoin> acceptCall(String callId) async =>
      LiveJoin.fromJson(await _api.postMap('/live/call/$callId/accept'));

  Future<void> declineCall(String callId) =>
      _api.postMap('/live/call/$callId/decline');

  Future<void> endCall(String callId) => _api.postMap('/live/call/$callId/end');

  Future<CallInfo> call(String callId) async {
    final data = await _api.getMap('/live/call/$callId');
    return CallInfo.fromJson(_map(data['call']) ?? data);
  }

  /// My 1-1 call history, newest first (server order kept).
  Future<List<CallHistoryEntry>> callHistory() async {
    final data = await _api.getMap('/live/call/history');
    final list = data['calls'];
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => CallHistoryEntry.fromJson(e.cast<String, dynamic>()))
        .where((c) => c.id.isNotEmpty)
        .toList();
  }

  // ------------------------------------------------------ admin support
  Future<List<SupportSession>> adminSupportSessions() async {
    final data = await _api.getMap('/admin/live/support');
    final list = data['sessions'];
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => SupportSession.fromJson(e.cast<String, dynamic>()))
        .where((s) => s.id.isNotEmpty)
        .toList();
  }

  Future<LiveJoin> adminJoinSupport(String sessionId) async =>
      LiveJoin.fromJson(
          await _api.postMap('/admin/live/support/$sessionId/join'));

  Future<void> adminEndSupport(String sessionId) =>
      _api.postMap('/admin/live/support/$sessionId/end');

  // --------------------------------------------------------- admin demo
  Future<LiveJoin> adminStartDemo() async =>
      LiveJoin.fromJson(await _api.postMap('/admin/live/demo/start'));

  Future<void> adminEndDemo() => _api.postMap('/admin/live/demo/end');

  Future<LiveJoin> adminDemo() async =>
      LiveJoin.fromJson(await _api.getMap('/admin/live/demo'));

  // -------------------------------------------------------- admin group
  Future<LiveJoin> adminStartGroup() async =>
      LiveJoin.fromJson(await _api.postMap('/admin/live/group/start'));

  Future<void> adminEndGroup() => _api.postMap('/admin/live/group/end');

  Future<LiveJoin> adminGroup() async =>
      LiveJoin.fromJson(await _api.getMap('/admin/live/group'));

  Future<List<GroupParticipant>> adminGroupParticipants() async {
    final data = await _api.getMap('/admin/live/group/participants');
    final list = data['participants'];
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => GroupParticipant.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<void> adminGroupSpeak(String userId, {required bool allow}) => _api
      .postMap('/admin/live/group/speak', {'userId': userId, 'allow': allow});

  Future<void> adminGroupSpeakAll({required bool allow}) =>
      _api.postMap('/admin/live/group/speak', {'all': true, 'allow': allow});

  // --------------------------------------------------------- admin call
  Future<LiveJoin> adminCall(String userId, {required bool video}) async =>
      LiveJoin.fromJson(await _api
          .postMap('/admin/live/call', {'userId': userId, 'video': video}));
}
