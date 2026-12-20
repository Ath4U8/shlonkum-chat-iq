part of 'main.dart';

// المكالمات الصوتية — المرحلة 1 (مجانية بالكامل):
// WebRTC مباشر بين الجهازين + STUN من Google، والإشارات (رنين/قبول/SDP/ICE)
// تتبادل عبر جدول iq_calls في Supabase مع استطلاع دوري.

class CallEngine {
  static bool inCall = false;
  static const Duration ringTimeout = Duration(seconds: 45);

  static const List<Map<String, dynamic>> iceServers = [
    {'urls': 'stun:stun.l.google.com:19302'},
    {'urls': 'stun:stun1.l.google.com:19302'},
  ];

  // ابدأ مكالمة صوتية من شاشة الدردشة
  static Future<void> startOutgoing(
    BuildContext context, {
    required String number,
    required String name,
    String photo = '',
  }) async {
    if (inCall) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('توجد مكالمة جارية حالياً')),
      );
      return;
    }
    if (!iqIsPersonalNumber(number)) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('جاري الاتصال...')),
    );
    try {
      final rows = await ApiClient.insertReturning('calls', {
        'caller': LocalStore.personalNumber,
        'callee': number,
        'channel': iqSecureId(),
        'status': 'ringing',
      });
      if (rows.isEmpty) throw const FormatException('call_create_failed');
      final callId = '${rows.first['id']}';
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CallScreen(
            callId: callId,
            isCaller: true,
            peerName: name,
            peerNumber: number,
            peerPhoto: photo,
          ),
        ),
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر بدء المكالمة، تحقق من الاتصال')),
        );
      }
    }
  }
}

// ===== مراقب المكالمات الواردة =====
// يستطلع جدول iq_calls كل 4 ثوانٍ بحثاً عن رنين موجه إليّ.
// يعمل فقط والتطبيق مفتوح (المرحلة 1).

class CallWatcher {
  static Timer? _t;
  static bool _busy = false;
  static bool _channelReady = false;
  static final Set<String> dismissed = <String>{};

  // انشاء قناة اشعارات المكالمات (رنين + اهتزاز) — يجب ان تكون موجودة
  // قبل وصول اي اشعار مكالمة من الـ Worker (channel_id = iq_calls)
  static Future<void> _setupChannel() async {
    if (_channelReady) return;
    _channelReady = true;
    if (!Platform.isAndroid) return;
    try {
      final plugin = lnotif.FlutterLocalNotificationsPlugin();
      final android = plugin
          .resolvePlatformSpecificImplementation<
              lnotif.AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(
        const lnotif.AndroidNotificationChannel(
          'iq_calls',
          'مكالمات شلونكم',
          description: 'رنين المكالمات الواردة',
          importance: lnotif.Importance.max,
          playSound: true,
          enableVibration: true,
        ),
      );
    } catch (_) {}
  }

  static void start() {
    if (_t != null) return;
    _t = Timer.periodic(const Duration(seconds: 4), (_) => _tick());
    _setupChannel();
  }

  static Future<void> _tick() async {
    if (_busy || CallEngine.inCall) return;
    final me = LocalStore.personalNumber;
    if (me.isEmpty || LocalStore.token.isEmpty) return;
    _busy = true;
    try {
      final since = DateTime.now()
          .toUtc()
          .subtract(const Duration(seconds: 60))
          .toIso8601String();
      final rows = await ApiClient.getRows('calls', {
        'select': 'id,caller,channel,created_at',
        'callee': 'eq.$me',
        'status': 'eq.ringing',
        'created_at': 'gte.$since',
        'order': 'created_at.desc',
        'limit': '1',
      });
      if (rows.isEmpty) return;
      final row = rows.first;
      final id = '${row['id']}';
      if (dismissed.contains(id) || CallEngine.inCall) return;
      dismissed.add(id);
      if (dismissed.length > 30) dismissed.clear();
      final nav = iqNavigatorKey.currentState;
      if (nav == null) return;
      // ابحث عن اسم وصورة المتصل من جهات الاتصال
      String name = '${row['caller']}';
      String photo = '';
      for (final f in LocalStore.contacts) {
        if ('${f['friend_number']}' == name) {
          name = '${f['name'] ?? name}';
          photo = '${f['photo'] ?? ''}';
          break;
        }
      }
      try {
        Vibration.vibrate(pattern: [400, 800, 400, 800, 400, 800]);
      } catch (_) {}
      CallEngine.inCall = true;
      try {
        await nav.push(
          MaterialPageRoute(
            builder: (_) => CallScreen(
              callId: id,
              isCaller: false,
              peerName: name,
              peerNumber: '${row['caller']}',
              peerPhoto: photo,
            ),
          ),
        );
      } finally {
        CallEngine.inCall = false;
      }
    } catch (_) {} finally {
      _busy = false;
    }
  }
}

// ===== شاشة المكالمة =====

class CallScreen extends StatefulWidget {
  final String callId;
  final bool isCaller;
  final String peerName;
  final String peerNumber;
  final String peerPhoto;

  const CallScreen({
    super.key,
    required this.callId,
    required this.isCaller,
    required this.peerName,
    required this.peerNumber,
    this.peerPhoto = '',
  });

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  String _status = ''; // ringing | accepted | rejected | ended | ...
  String _uiState = 'wait'; // wait | incoming | active | ended
  String _note = '';
  int _seconds = 0;
  Timer? _poll;
  Timer? _clock;
  bool _micOn = true;
  bool _speaker = true;
  bool _closed = false;

  fw.RTCPeerConnection? _pc;
  fw.MediaStream? _local;
  fw.MediaStream? _remote;
  final fw.RTCVideoRenderer _remoteRenderer = fw.RTCVideoRenderer();
  final List<dynamic> _myIce = [];
  int _seenRemoteIce = 0;
  bool _sdpDone = false;
  final rec.AudioRecorder _micProbe = rec.AudioRecorder();

  @override
  void initState() {
    super.initState();
    CallEngine.inCall = true;
    _setup();
  }

  Future<void> _setup() async {
    try {
      await _remoteRenderer.initialize();
    } catch (_) {}
    try {
      if (!await _micProbe.hasPermission()) {
        _fail('يحتاج التطبيق إذن الميكروفون لإجراء المكالمة');
        return;
      }
    } catch (_) {}
    _status = 'ringing';
    if (!widget.isCaller) {
      setState(() => _uiState = 'incoming');
      return; // ننتظر قرار المستخدم (قبول/رفض)
    }
    setState(() {
      _uiState = 'wait';
      _note = 'جاري الاتصال...';
    });
    await _beginWebRtc(asCaller: true);
    _startPoll();
    // مهلة الرنين
    Future.delayed(CallEngine.ringTimeout, () {
      if (!_closed && _status == 'ringing') {
        _setStatus('missed');
        _fail('لم يرد الطرف الآخر');
      }
    });
  }

  Future<void> _accept() async {
    setState(() {
      _uiState = 'wait';
      _note = 'جاري الاتصال...';
    });
    await _beginWebRtc(asCaller: false);
    _startPoll();
  }

  Future<void> _reject() async {
    await _setStatus('rejected');
    _close('تم رفض المكالمة');
  }

  Future<void> _beginWebRtc({required bool asCaller}) async {
    try {
      final pc = await fw.createPeerConnection({
        'iceServers': CallEngine.iceServers,
        'sdpSemantics': 'unified-plan',
      });
      _pc = pc;
      pc.onIceCandidate = (c) {
        if (c.candidate == null) return;
        try {
          _myIce.add(c.toMap());
          _patchIce();
        } catch (_) {}
      };
      pc.onTrack = (event) {
        if (event.streams.isEmpty) return;
        _remote = event.streams[0];
        try {
          _remoteRenderer.srcObject = _remote;
        } catch (_) {}
        try {
          fw.Helper.setSpeakerphoneOn(_speaker);
        } catch (_) {}
      };
      pc.onConnectionState = (s) {
        if (!mounted) return;
        if (s == fw.RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          _onConnected();
        } else if (s ==
                fw.RTCPeerConnectionState.RTCPeerConnectionStateFailed &&
            _uiState != 'ended') {
          _fail('تعذر اكتمال الاتصال — الشبكة ضعيفة عند أحد الطرفين');
        }
      };

      final stream = await fw.navigator.mediaDevices
          .getUserMedia({'audio': true, 'video': false});
      _local = stream;
      for (final t in stream.getAudioTracks()) {
        await pc.addTrack(t, stream);
      }

      Map row = {};
      try {
        final rows = await ApiClient.getRows('calls', {
          'select': '*',
          'id': 'eq.${widget.callId}',
          'limit': '1',
        });
        if (rows.isNotEmpty) row = rows.first as Map;
      } catch (_) {}

      if (asCaller) {
        final offer = await pc.createOffer({'offerToReceiveAudio': 1});
        await pc.setLocalDescription(offer);
        await _patch({
          'offer': jsonEncode(offer.toMap()),
        });
      } else {
        final offerRaw = '${row['offer'] ?? ''}';
        if (offerRaw.isEmpty) {
          _fail('انتهت صلاحية الطلب');
          return;
        }
        final om = jsonDecode(offerRaw) as Map;
        await pc.setRemoteDescription(
          fw.RTCSessionDescription('${om['sdp']}', '${om['type']}'),
        );
        final answer = await pc.createAnswer({'offerToReceiveAudio': 1});
        await pc.setLocalDescription(answer);
        await _patch({
          'status': 'accepted',
          'answer': jsonEncode(answer.toMap()),
        });
        _status = 'accepted';
      }
      _sdpDone = true;
    } catch (_) {
      _fail('تعذر بدء الصوت — تأكد من إذن الميكروفون والاتصال');
    }
  }

  void _startPoll() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(milliseconds: 1300), (_) => _tick());
  }

  Future<void> _tick() async {
    if (_closed || _pc == null) return;
    try {
      final rows = await ApiClient.getRows('calls', {
        'select': '*',
        'id': 'eq.${widget.callId}',
        'limit': '1',
      });
      if (rows.isEmpty) return;
      final row = rows.first as Map;
      final st = '${row['status'] ?? ''}';
      if (st != _status) {
        _status = st;
        if (st == 'rejected' && widget.isCaller) {
          _close('تم رفض المكالمة');
          return;
        }
        if (st == 'cancelled' && !widget.isCaller) {
          _close('ألغى المتصل الطلب');
          return;
        }
        if ((st == 'ended' || st == 'missed' || st == 'failed') &&
            _uiState != 'ended') {
          _close(_statusText(st));
          return;
        }
      }
      // SDP الطرف الآخر
      if (widget.isCaller && !_sdpDone) return;
      if (widget.isCaller) {
        final ansRaw = '${row['answer'] ?? ''}';
        if (ansRaw.isNotEmpty) {
          final pc = _pc;
          final sig = (await pc?.getRemoteDescription())?.sdp;
          if (sig == null) {
            final am = jsonDecode(ansRaw) as Map;
            await pc?.setRemoteDescription(
              fw.RTCSessionDescription('${am['sdp']}', '${am['type']}'),
            );
          }
        }
      }
      // ICE الطرف الآخر
      final remoteIceRaw = widget.isCaller
          ? row['callee_ice']
          : row['caller_ice'];
      if (remoteIceRaw is List && remoteIceRaw.length > _seenRemoteIce) {
        for (int i = _seenRemoteIce; i < remoteIceRaw.length; i++) {
          try {
            final m = remoteIceRaw[i];
            final cand = m is Map
                ? m
                : (jsonDecode('$m') as Map);
            await _pc?.addCandidate(fw.RTCIceCandidate(
              '${cand['candidate']}',
              '${cand['sdpMid'] ?? ''}',
              (cand['sdpMLineIndex'] ?? 0) as int?,
            ));
          } catch (_) {}
        }
        _seenRemoteIce = remoteIceRaw.length;
      }
    } catch (_) {}
  }

  Future<void> _patchIce() async {
    try {
      await _patch(widget.isCaller
          ? {'caller_ice': _myIce}
          : {'callee_ice': _myIce});
    } catch (_) {}
  }

  Future<void> _patch(Map<String, dynamic> body) async {
    await ApiClient.updateRows('calls', {
      'id': 'eq.${widget.callId}',
    }, body);
  }

  Future<void> _setStatus(String s) async {
    try {
      await _patch({'status': s});
      _status = s;
    } catch (_) {}
  }

  void _onConnected() {
    if (!mounted || _uiState == 'active') return;
    try {
      fw.Helper.setSpeakerphoneOn(_speaker);
    } catch (_) {}
    setState(() {
      _uiState = 'active';
      _note = 'متصل';
    });
    _clock?.cancel();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _seconds++);
    });
  }

  void _fail(String msg) {
    if (_closed) return;
    if (widget.isCaller && _status == 'ringing') {
      _setStatus('missed');
    } else {
      _setStatus('failed');
    }
    _close(msg);
  }

  String _statusText(String st) {
    switch (st) {
      case 'rejected':
        return 'تم رفض المكالمة';
      case 'missed':
        return 'لم يرد الطرف الآخر';
      case 'cancelled':
        return 'أُلغيت المكالمة';
      case 'ended':
        return 'انتهت المكالمة';
      case 'failed':
        return 'فشل الاتصال';
    }
    return 'انتهت المكالمة';
  }

  Future<void> _hangUp() async {
    if (_uiState == 'wait' && widget.isCaller) {
      await _setStatus('cancelled');
    } else {
      await _setStatus('ended');
    }
    _close(null);
  }

  void _close(String? note) {
    if (_closed) return;
    _closed = true;
    _poll?.cancel();
    _clock?.cancel();
    try {
      _local?.getTracks().forEach((t) {
        t.enabled = false;
      });
    } catch (_) {}
    try {
      _pc?.close();
    } catch (_) {}
    _pc = null;
    if (mounted) {
      if (note != null && note.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(note), duration: const Duration(seconds: 3)),
        );
      }
      Navigator.of(context).pop();
    }
  }

  String _fmt(int s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final ss = (s % 60).toString().padLeft(2, '0');
    return '$m:$ss';
  }

  @override
  void dispose() {
    _closed = true;
    _poll?.cancel();
    _clock?.cancel();
    try {
      _pc?.close();
    } catch (_) {}
    try {
      _local?.dispose();
    } catch (_) {}
    try {
      _remoteRenderer.dispose();
    } catch (_) {}
    try {
      _micProbe.dispose();
    } catch (_) {}
    CallEngine.inCall = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = const Color(0xFF0D1226);
    return Scaffold(
      backgroundColor: dark,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF141B3D), Color(0xFF0D1226)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 40),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: const BoxDecoration(
                  gradient: kGoldGradient,
                  shape: BoxShape.circle,
                ),
                child: UserAvatar(photo: widget.peerPhoto, radius: 52),
              ),
              const SizedBox(height: 16),
              Text(
                widget.peerName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                widget.peerNumber,
                style: const TextStyle(color: Colors.white54, fontSize: 13),
                textDirection: TextDirection.ltr,
              ),
              const SizedBox(height: 10),
              Text(
                _uiState == 'active' ? _fmt(_seconds) : _note,
                style: const TextStyle(color: kGoldLight, fontSize: 16),
              ),
              const Spacer(),
              // مكوّن الصوت البعيد (غير مرئي — لضمان تشغيل الصوت)
              SizedBox(
                width: 0,
                height: 0,
                child: fw.RTCVideoView(_remoteRenderer),
              ),
              if (_uiState == 'incoming') ...[
                const Text(
                  'مكالمة صوتية واردة',
                  style: TextStyle(color: Colors.white70, fontSize: 15),
                ),
                const SizedBox(height: 26),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _round(Icons.call_end, Colors.red, 'رفض', _reject),
                    _round(Icons.call, Colors.green, 'قبول', _accept),
                  ],
                ),
              ] else if (_uiState == 'ended') ...[
                const SizedBox(height: 20),
              ] else ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _round(
                      _micOn ? Icons.mic : Icons.mic_off,
                      _micOn ? Colors.white24 : kGold,
                      _micOn ? 'كتم' : 'إلغاء الكتم',
                      () {
                        setState(() => _micOn = !_micOn);
                        try {
                          for (final t in _local?.getAudioTracks() ?? []) {
                            t.enabled = _micOn;
                          }
                        } catch (_) {}
                      },
                    ),
                    _round(
                      _speaker ? Icons.volume_up : Icons.volume_off,
                      _speaker ? kGold : Colors.white24,
                      _speaker ? 'السماعة' : 'السماعات',
                      () {
                        setState(() => _speaker = !_speaker);
                        try {
                          fw.Helper.setSpeakerphoneOn(_speaker);
                        } catch (_) {}
                      },
                    ),
                    _round(Icons.call_end, Colors.red, 'إنهاء', _hangUp),
                  ],
                ),
              ],
              const SizedBox(height: 60),
            ],
          ),
        ),
      ),
    );
  }

  Widget _round(IconData icon, Color color, String label, VoidCallback onTap) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 66,
            height: 66,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withOpacity(0.4),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 30),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
      ],
    );
  }
}
