// [الملف الكامل لـ mam.dart - نسخة كاملة جاهزة: أصدقاء، محادثة، 6 ألعاب متعددة اللاعبين]
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vibration/vibration.dart';

// استيراد الألعاب
import 'games/tictactoe_multiplayer.dart';
import 'games/trivia_multiplayer.dart';
import 'games/word_chain_multiplayer.dart';
import 'games/letter_sort_multiplayer.dart';
import 'games/bubble_shooter_multiplayer.dart';
import 'games/multiplayer_game_screen.dart';

const List<String> kApiBaseUrls = [
  'https://iq-api.a00072288.workers.dev',
  'https://tfcpkoozqttdzligfizu.supabase.co',  // Project URL بتاعك
];
const String kTablePrefix = 'iq_';
const String kApiAnonKey = 'sb_publishable_nbqpxqvicOkjDlrtQmbrug_J0r557Sv';  // Anon key بتاعك
const String kArabicFont = 'Noto Naskh Arabic';

const Color kRoyal = Color(0xFF1B3A8F);
const Color kTurquoise = Color(0xFF00C2A8);
const Color kGold = Color(0xFFD9A441);
const Color kBeige = Color(0xFFFBF7EE);
const Color kNight = Color(0xFF0A1B52);
const Color kGoldLight = Color(0xFFF3D98B);
const Color kGoldDeep = Color(0xFFB9852C);

const LinearGradient kHeaderGradient = LinearGradient(
  begin: Alignment.topRight,
  end: Alignment.bottomLeft,
  colors: [kNight, kRoyal, Color(0xFF2858C8)],
);
const LinearGradient kGoldGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFFFE599), kGoldLight, kGold, kGoldDeep],
);

Route<T> iqRoute<T>(Widget page, {int ms = 320}) {
  return PageRouteBuilder<T>(
    transitionDuration: Duration(milliseconds: ms),
    reverseTransitionDuration: Duration(milliseconds: (ms * 0.8).round()),
    pageBuilder: (_, __, ___) => page,
    transitionsBuilder: (_, anim, __, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(begin: const Offset(0.04, 0.02), end: Offset.zero).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class PressScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  const PressScale({super.key, required this.child, this.onTap, this.scale = 0.97});
  @override State<PressScale> createState() => _PressScaleState();
}
class _PressScaleState extends State<PressScale> {
  bool _down = false;
  @override Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(scale: _down ? widget.scale : 1.0, duration: const Duration(milliseconds: 110), child: widget.child),
    );
  }
}

class GeoPattern extends StatelessWidget {
  final Color color;
  const GeoPattern({super.key, this.color = const Color(0x1CFFFFFF)});
  @override Widget build(BuildContext context) => Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: GeoPatternPainter(color: color))));
}

class GeoPatternPainter extends CustomPainter {
  final Color color;
  GeoPatternPainter({required this.color});
  @override void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 0.85;
    for (double y = 0; y < size.height + 46; y += 46) {
      for (double x = 0; x < size.width + 46; x += 46) {
        _star(canvas, p, Offset(x, y), 20);
      }
    }
  }
  void _star(Canvas canvas, Paint p, Offset c, double r) {
    for (final rot in [0.0, pi / 4]) {
      final path = Path();
      for (int i = 0; i < 4; i++) {
        final a = rot + i * pi / 2 + pi / 4;
        final pt = Offset(c.dx + r * cos(a), c.dy + r * sin(a));
        if (i == 0) path.moveTo(pt.dx, pt.dy); else path.lineTo(pt.dx, pt.dy);
      }
      path.close(); canvas.drawPath(path, p);
    }
  }
  @override bool shouldRepaint(covariant CustomPainter old) => false;
}

class ArchFrame extends StatelessWidget {
  final double width, height;
  final Widget child;
  const ArchFrame({super.key, required this.width, required this.height, required this.child});
  @override Widget build(BuildContext context) {
    return Container(width: width, height: height, decoration: BoxDecoration(boxShadow: [BoxShadow(color: kGold.withOpacity(0.35), blurRadius: 18)]),
      child: Stack(children: [
        Positioned.fill(child: ClipPath(clipper: ArchClipper(), child: Container(decoration: const BoxDecoration(gradient: kGoldGradient)))),
        Positioned.fill(child: Padding(padding: const EdgeInsets.all(3.5), child: ClipPath(clipper: ArchClipper(), child: Container(color: Colors.white, child: child)))),
      ]));
  }
}
class ArchClipper extends CustomClipper<Path> {
  @override Path getClip(Size s) {
    final p = Path(); p.moveTo(0, s.height); p.lineTo(0, s.height * 0.5);
    p.cubicTo(0, s.height * 0.25, s.width * 0.38, s.height * 0.12, s.width * 0.5, 0);
    p.cubicTo(s.width * 0.62, s.height * 0.12, s.width, s.height * 0.25, s.width, s.height * 0.5);
    p.lineTo(s.width, s.height); p.close(); return p;
  }
  @override bool shouldReclip(covariant CustomClipper<Path> old) => false;
}

class OrnamentDivider extends StatelessWidget {
  const OrnamentDivider({super.key});
  @override Widget build(BuildContext context) => Row(children: [Expanded(child: Container(height: 1, color: kGold)), const Icon(Icons.star, color: kGold, size: 12), Expanded(child: Container(height: 1, color: kGold))]);
}

class GoldCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets? margin, padding;
  const GoldCard({super.key, required this.child, this.margin, this.padding});
  @override Widget build(BuildContext context) => Container(margin: margin, padding: const EdgeInsets.all(1.5), decoration: BoxDecoration(gradient: kGoldGradient, borderRadius: BorderRadius.circular(20)),
    child: Container(padding: padding, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18.5)), child: child));
}

class GradientButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  const GradientButton({super.key, required this.label, this.onPressed, this.loading = false});
  @override Widget build(BuildContext context) => PressScale(onTap: onPressed, child: Container(height: 55, decoration: BoxDecoration(gradient: kHeaderGradient, borderRadius: BorderRadius.circular(17), border: Border.all(color: kGoldLight)),
    child: Center(child: loading ? const CircularProgressIndicator(color: Colors.white) : Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)))));
}

PreferredSizeWidget iqAppBar({required Widget title, List<Widget>? actions, PreferredSizeWidget? bottom, bool center = true}) {
  return AppBar(backgroundColor: Colors.transparent, elevation: 0, foregroundColor: Colors.white, centerTitle: center, title: title, actions: actions, bottom: bottom,
    flexibleSpace: Stack(fit: StackFit.expand, children: [Container(decoration: const BoxDecoration(gradient: kHeaderGradient)), const GeoPattern()]));
}

InputDecoration iqInput(String hint) => InputDecoration(hintText: hint, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)));

class ApiClient {
  static int _preferred = 0;
  static int get preferredIndex => _preferred;
  static Duration _clockOffset = Duration.zero;
  static Duration get clockOffset => _clockOffset;

  static List<int> get _order => [_preferred, ...List.generate(kApiBaseUrls.length, (i) => i).where((i) => i != _preferred)];
  static Map<String, String> get _headers => {'apikey': kApiAnonKey, 'Authorization': 'Bearer $kApiAnonKey', 'Content-Type': 'application/json', 'Prefer': 'return=representation'};

  static Uri _uri(String base, String table, [Map<String, String>? query]) {
    final u = Uri.parse('$base/rest/v1/$kTablePrefix$table');
    return query == null ? u : u.replace(queryParameters: query);
  }

  static String imageUrl(String name, int baseIndex) => '${kApiBaseUrls[baseIndex]}/storage/v1/object/public/iq-images/$name';

  static Future<http.Response> _request(String method, String table, Map<String, String>? query, {Object? body}) async {
    for (final i in _order) {
      try {
        final uri = _uri(kApiBaseUrls[i], table, query);
        final req = method == 'GET' ? http.get(uri, headers: _headers) : (method == 'POST' ? http.post(uri, headers: _headers, body: jsonEncode(body)) : http.patch(uri, headers: _headers, body: jsonEncode(body)));
        final res = await req.timeout(const Duration(seconds: 10));
        _preferred = i;
        return res;
      } catch (_) {}
    }
    throw Exception('Connection Failed');
  }

  static Future<List> getRows(String table, Map<String, String> query) async {
    final res = await _request('GET', table, query);
    return jsonDecode(res.body) as List;
  }

  static Future<void> insertRow(String table, Object body) async => await _request('POST', table, null, body: body);
  static Future<List> insertReturning(String table, Object body) async {
    final res = await _request('POST', table, null, body: body);
    return jsonDecode(res.body) as List;
  }
  static Future<void> updateRows(String table, Map<String, String> query, Map<String, dynamic> body) async => await _request('PATCH', table, query, body: body);

  static Future<String> uploadImage(File file) async {
    final bytes = await file.readAsBytes();
    final name = '${DateTime.now().millisecondsSinceEpoch}.jpg';
    await http.post(Uri.parse('${kApiBaseUrls[_preferred]}/storage/v1/object/iq-images/$name'), headers: _headers, body: bytes);
    return name;
  }

  // --- دوال الألعاب المتعددة اللاعبين ---
  static Future<Map<String, dynamic>> createChallenge({required String challengerNumber, required String challengedNumber, required String gameType}) async {
    final res = await _request('POST', 'game_challenges', null, body: {
      'challenger_number': challengerNumber, 'challenged_number': challengedNumber, 'game_type': gameType, 'status': 'pending', 'game_data': {}, 'current_turn': challengerNumber
    });
    return (jsonDecode(res.body) as List).first;
  }

  static Future<void> acceptChallenge(String id, String num) async => await _request('PATCH', 'game_challenges', {'id': 'eq.$id'}, body: {'status': 'accepted', 'current_turn': num});
  static Future<void> declineChallenge(String id) async => await _request('PATCH', 'game_challenges', {'id': 'eq.$id'}, body: {'status': 'declined'});
  static Future<void> finishChallenge({required String challengeId, required String winnerNumber, required Map<String, dynamic> finalGameData}) async {
    await _request('PATCH', 'game_challenges', {'id': 'eq.$challengeId'}, body: {'status': 'finished', 'winner_number': winnerNumber, 'game_data': finalGameData, 'finished_at': DateTime.now().toUtc().toIso8601String()});
  }

  static Future<Map<String, dynamic>?> getChallenge(String id) async {
    final res = await _request('GET', 'game_challenges', {'id': 'eq.$id'});
    final list = jsonDecode(res.body) as List;
    return list.isEmpty ? null : list.first;
  }

  static Future<void> makeMove({required String challengeId, required String playerNumber, required Map<String, dynamic> moveData, required int turnNumber, required Map<String, dynamic> updatedGameData, required String nextTurn}) async {
    await _request('POST', 'game_moves', null, body: {'challenge_id': int.parse(challengeId), 'player_number': playerNumber, 'move_data': moveData, 'turn_number': turnNumber});
    await _request('PATCH', 'game_challenges', {'id': 'eq.$challengeId'}, body: {'game_data': updatedGameData, 'current_turn': nextTurn});
  }

  static void subscribeToChallenge(String id, Function(Map<String, dynamic>) onUpdate, Function() onError) {
    Timer.periodic(const Duration(seconds: 2), (t) async {
      try {
        final c = await getChallenge(id);
        if (c != null) { onUpdate(c); if (c['status'] == 'finished' || c['status'] == 'declined') t.cancel(); }
      } catch (_) { onError(); t.cancel(); }
    });
  }

  // --- دوال الرسائل ---
  static Future<List> getMessages(String myNumber, String friendNumber) async {
    final res = await _request('GET', 'messages', {
      'or': '(and(sender_number.eq.$myNumber,receiver_number.eq.$friendNumber),and(sender_number.eq.$friendNumber,receiver_number.eq.$myNumber))',
      'order': 'created_at.asc'
    });
    return jsonDecode(res.body) as List;
  }

  static Future<void> sendMessage({required String sender, required String receiver, required String text, String type = 'text'}) async {
    await _request('POST', 'messages', null, body: {
      'sender_number': sender, 'receiver_number': receiver, 'content': text, 'type': type, 'read': false
    });
  }

  static Future<void> markAsRead(String myNumber, String friendNumber) async {
    await _request('PATCH', 'messages', {
      'sender_number': 'eq.$friendNumber',
      'receiver_number': 'eq.$myNumber',
      'read': 'eq.false'
    }, body: {'read': true});
  }
}

class LocalStore {
  static String name = '', password = '', personalNumber = '', status = '', photoPath = '', photoName = '', photoSyncedPath = '';
  static List contacts = [], messages = [];
  static Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    p.setString('name', name); p.setString('password', password); p.setString('personalNumber', personalNumber);
    p.setString('status', status); p.setString('photoPath', photoPath); p.setString('contacts', jsonEncode(contacts));
  }
  static Future<bool> load() async {
    final p = await SharedPreferences.getInstance();
    name = p.getString('name') ?? ''; personalNumber = p.getString('personalNumber') ?? '';
    final c = p.getString('contacts'); if (c != null) contacts = jsonDecode(c);
    return personalNumber.length == 9;
  }
}

// ===================== شاشة المحادثة =====================
class ChatScreen extends StatefulWidget {
  final Map friend;
  const ChatScreen({super.key, required this.friend});
  @override State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  Timer? _pollTimer;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) => _loadMessages());
    ApiClient.markAsRead(LocalStore.personalNumber, widget.friend['friend_number']);
  }

  @override
  void dispose() { _pollTimer?.cancel(); _controller.dispose(); _scrollController.dispose(); super.dispose(); }

  Future<void> _loadMessages() async {
    try {
      final msgs = await ApiClient.getMessages(LocalStore.personalNumber, widget.friend['friend_number']);
      if (mounted) {
        setState(() {
          _messages = msgs.cast<Map<String, dynamic>>();
          _loading = false;
        });
        _scrollToBottom();
      }
    } catch (_) { if (mounted) setState(() => _loading = false); }
  }

  void _scrollToBottom() { WidgetsBinding.instance.addPostFrameCallback((_) { if (_scrollController.hasClients) _scrollController.animateTo(_scrollController.position.maxScrollExtent, duration: const Duration(milliseconds: 200), curve: Curves.easeOut); }); }

  void _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();
    await ApiClient.sendMessage(sender: LocalStore.personalNumber, receiver: widget.friend['friend_number'], text: text);
    _loadMessages();
  }

  @override
  Widget build(BuildContext context) {
    final mine = LocalStore.personalNumber;
    return Scaffold(
      appBar: iqAppBar(
        title: Row(children: [
          CircleAvatar(backgroundColor: kRoyal, child: Text(widget.friend['name']?[0] ?? '?', style: const TextStyle(color: Colors.white))),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.friend['name'] ?? 'صديق', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const Text('أونلاين', style: TextStyle(fontSize: 11, color: Colors.white70)),
          ]),
        ]),
      ),
      body: Column(children: [
        Expanded(child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _messages.isEmpty
                ? const Center(child: Text('لا توجد رسائل بعد', style: TextStyle(color: Colors.grey)))
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length,
                    itemBuilder: (_, i) {
                      final m = _messages[i];
                      final isMe = m['sender_number'] == mine;
                      return Align(
                        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                          decoration: BoxDecoration(
                            color: isMe ? kRoyal : Colors.grey[200],
                            borderRadius: BorderRadius.only(
                              topLeft: const Radius.circular(18),
                              topRight: const Radius.circular(18),
                              bottomLeft: Radius.circular(isMe ? 18 : 4),
                              bottomRight: Radius.circular(isMe ? 4 : 18),
                            ),
                          ),
                          child: Text(m['content'] ?? '', style: TextStyle(color: isMe ? Colors.white : Colors.black87, fontSize: 15)),
                        ),
                      );
                    },
                  )),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 4)]),
          child: Row(children: [
            Expanded(child: TextField(controller: _controller, decoration: iqInput('اكتب رسالة...'), onSubmitted: (_) => _send())),
            const SizedBox(width: 8),
            PressScale(onTap: _send, child: Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(gradient: kHeaderGradient, shape: BoxShape.circle), child: const Icon(Icons.send, color: Colors.white))),
          ]),
        ),
      ]),
    );
  }
}

// ===================== تبويب الألعاب =====================
class GamesTab extends StatefulWidget {
  const GamesTab({super.key});
  @override State<GamesTab> createState() => _GamesTabState();
}

class _GamesTabState extends State<GamesTab> {
  List<Map<String, dynamic>> _pending = [];
  Timer? _timer;

  @override
  void initState() { super.initState(); _checkChallenges(); _timer = Timer.periodic(const Duration(seconds: 5), (_) => _checkChallenges()); }
  @override void dispose() { _timer?.cancel(); super.dispose(); }

  Future<void> _checkChallenges() async {
    try {
      final res = await ApiClient.getRows('game_challenges', {
        'challenged_number': 'eq.${LocalStore.personalNumber}',
        'status': 'eq.pending'
      });
      if (mounted) setState(() => _pending = res.cast<Map<String, dynamic>>());
    } catch (_) {}
  }

  void _challengeFriend(String gameType, String gameName) async {
    if (LocalStore.contacts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أضف أصدقاء أولاً لتتمكن من تحديهم!')));
      return;
    }
    final friend = await showModalBottomSheet<Map>(
      context: context, isScrollControlled: true,
      builder: (c) => DraggableScrollableSheet(
        initialChildSize: 0.6, minChildSize: 0.4, maxChildSize: 0.9,
        builder: (_, controller) => Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
          child: Column(children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 16),
            Text('اختر صديقاً لتحديه في $gameName', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 16),
            Expanded(child: ListView(controller: controller, children: [
              for (final f in LocalStore.contacts)
                ListTile(
                  leading: CircleAvatar(backgroundColor: kRoyal, child: Text(f['name']?[0] ?? '?', style: const TextStyle(color: Colors.white))),
                  title: Text(f['name'] ?? 'صديق'),
                  subtitle: Text(f['friend_number'] ?? ''),
                  onTap: () => Navigator.pop(c, f),
                )
            ])),
          ]),
        ),
      ),
    );
    if (friend != null) {
      final challenge = await ApiClient.createChallenge(challengerNumber: LocalStore.personalNumber, challengedNumber: friend['friend_number'], gameType: gameType);
      if (!mounted) return;
      _goToGame(challenge, true, friend['name']);
    }
  }

  void _goToGame(Map<String, dynamic> c, bool isChallenger, String oppName) {
    Widget screen;
    String challengeId = c['id'].toString();
    String oppNumber = isChallenger ? c['challenged_number'] : c['challenger_number'];
    switch (c['game_type']) {
      case 'tictactoe': screen = TicTacToeMultiplayer(challengeId: challengeId, isChallenger: isChallenger, opponentNumber: oppNumber, opponentName: oppName); break;
      case 'trivia': screen = TriviaMultiplayer(challengeId: challengeId, isChallenger: isChallenger, opponentNumber: oppNumber, opponentName: oppName); break;
      case 'word_chain': screen = WordChainMultiplayer(challengeId: challengeId, isChallenger: isChallenger, opponentNumber: oppNumber, opponentName: oppName); break;
      case 'letter_sort': screen = LetterSortMultiplayer(challengeId: challengeId, isChallenger: isChallenger, opponentNumber: oppNumber, opponentName: oppName); break;
      case 'bubble_shooter': screen = BubbleShooterMultiplayer(challengeId: challengeId, isChallenger: isChallenger, opponentNumber: oppNumber, opponentName: oppName); break;
      default: return;
    }
    Navigator.push(context, iqRoute(screen));
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(15),
      children: [
        if (_pending.isNotEmpty) ...[
          const Text('🔔 تحديات بانتظارك!', style: TextStyle(fontWeight: FontWeight.bold, color: kRoyal, fontSize: 16)),
          const SizedBox(height: 8),
          for (final p in _pending)
            Card(color: kGoldLight, child: ListTile(
              title: Text('تحدي من ${p['challenger_number']}'),
              subtitle: Text('لعبة: ${p['game_type']}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(icon: const Icon(Icons.check, color: Colors.green), onPressed: () async {
                  await ApiClient.acceptChallenge(p['id'].toString(), LocalStore.personalNumber);
                  _goToGame(p, false, 'صديق');
                }),
                IconButton(icon: const Icon(Icons.close, color: Colors.red), onPressed: () => ApiClient.declineChallenge(p['id'].toString())),
              ]),
            )),
          const Divider(height: 24),
        ],
        const Text('🎮 الألعاب المتاحة', style: TextStyle(fontWeight: FontWeight.bold, color: kRoyal, fontSize: 16)),
        const SizedBox(height: 12),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          mainAxisSpacing: 15,
          crossAxisSpacing: 15,
          children: [
            _gameCard('🧠', 'بنك المعلومات', '1000 سؤال متنوع', Colors.purple, () => _challengeFriend('trivia', 'بنك المعلومات')),
            _gameCard('❌', 'X - O', 'تحدّ صديقك الآن', Colors.blue, () => _challengeFriend('tictactoe', 'X-O')),
            _gameCard('🔗', 'الحبل', 'كلمات متسلسلة', Colors.orange, () => _challengeFriend('word_chain', 'الحبل')),
            _gameCard('🔤', 'ترتيب الحروف', 'لعبة ذكاء', Colors.teal, () => _challengeFriend('letter_sort', 'ترتيب الحروف')),
            _gameCard('🫧', 'قاذفة الفقاعات', 'آركيد ممتع', Colors.pink, () => _challengeFriend('bubble_shooter', 'قاذفة الفقاعات')),
            _gameCard('💍', 'محيبس', 'خمّن واخفِ الخاتم', Colors.red, () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('قريباً...')))),
          ],
        ),
      ],
    );
  }

  Widget _gameCard(String emoji, String title, String sub, Color color, VoidCallback onTap) {
    return PressScale(onTap: onTap, child: Container(
      decoration: BoxDecoration(color: color.withOpacity(0.85), borderRadius: BorderRadius.circular(20), border: Border.all(color: kGoldLight, width: 2), boxShadow: [BoxShadow(color: color.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 4))]),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(emoji, style: const TextStyle(fontSize: 42)),
        const SizedBox(height: 6),
        Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17)),
        Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        const SizedBox(height: 10),
        Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10)), child: const Text('تحدي صديق', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w600))),
      ]),
    ));
  }
}

// ===================== الشاشة الرئيسية (الأصدقاء + المجموعات + الألعاب) =====================
class Screen4Contacts extends StatefulWidget {
  const Screen4Contacts({super.key});
  @override State<Screen4Contacts> createState() => _Screen4ContactsState();
}

class _Screen4ContactsState extends State<Screen4Contacts> with SingleTickerProviderStateMixin {
  late TabController _tab;
  @override void initState() { super.initState(); _tab = TabController(length: 3, vsync: this); }

  void _addFriendDialog() {
    final nameCtrl = TextEditingController();
    final numCtrl = TextEditingController();
    showDialog(context: context, builder: (c) => AlertDialog(
      title: const Text('إضافة صديق'), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: nameCtrl, decoration: iqInput('اسم الصديق')),
        const SizedBox(height: 12),
        TextField(controller: numCtrl, decoration: iqInput('رقم الصديق (9 أرقام)'), keyboardType: TextInputType.number, maxLength: 9),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
        GradientButton(label: 'إضافة', onPressed: () {
          if (nameCtrl.text.isNotEmpty && numCtrl.text.length == 9) {
            setState(() => LocalStore.contacts.add({'name': nameCtrl.text, 'friend_number': numCtrl.text}));
            LocalStore.save();
            Navigator.pop(c);
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إضافة الصديق ✓')));
          }
        }),
      ],
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: iqAppBar(
        title: const Text('شلونكم چات'),
        actions: [IconButton(icon: const Icon(Icons.person_add), onPressed: _addFriendDialog, tooltip: 'إضافة صديق')],
        bottom: TabBar(controller: _tab, tabs: const [Tab(text: 'الأصدقاء'), Tab(text: 'المجموعات'), Tab(text: 'الألعاب')]),
      ),
      body: TabBarView(controller: _tab, children: [
        // تبويب الأصدقاء
        LocalStore.contacts.isEmpty
            ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.people_outline, size: 80, color: Colors.grey),
                const SizedBox(height: 16),
                const Text('لا يوجد أصدقاء بعد', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.grey)),
                const SizedBox(height: 8),
                const Text('اضغط + لإضافة صديق', style: TextStyle(color: Colors.grey)),
                const SizedBox(height: 24),
                GradientButton(label: 'إضافة أول صديق', onPressed: _addFriendDialog),
              ]))
            : ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: LocalStore.contacts.length,
                itemBuilder: (_, i) {
                  final f = LocalStore.contacts[i];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    elevation: 1,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: kGoldLight.withOpacity(0.5))),
                    child: ListTile(
                      leading: CircleAvatar(backgroundColor: kRoyal, child: Text(f['name']?[0] ?? '?', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
                      title: Text(f['name'] ?? 'صديق', style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(f['friend_number'] ?? '', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(icon: const Icon(Icons.chat_bubble, color: kRoyal), onPressed: () => Navigator.push(context, iqRoute(ChatScreen(friend: f))), tooltip: 'محادثة'),
                        IconButton(icon: const Icon(Icons.sports_esports, color: kGold), onPressed: () => _quickChallenge(f), tooltip: 'تحدي سريع'),
                        PopupMenuButton(itemBuilder: (_) => [
                          const PopupMenuItem(value: 'edit', child: Text('تعديل')),
                          const PopupMenuItem(value: 'delete', child: Text('حذف', style: TextStyle(color: Colors.red))),
                        ], onSelected: (v) { if (v == 'delete') _deleteFriend(i); }),
                      ]),
                      onTap: () => Navigator.push(context, iqRoute(ChatScreen(friend: f))),
                    ),
                  );
                },
              ),
        // تبويب المجموعات
        const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.groups_outlined, size: 80, color: Colors.grey),
          SizedBox(height: 16),
          Text('المجموعات - قيد التطوير', style: TextStyle(fontSize: 18, color: Colors.grey)),
        ])),
        // تبويب الألعاب
        const GamesTab(),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addFriendDialog,
        icon: const Icon(Icons.person_add),
        label: const Text('صديق جديد'),
        backgroundColor: kRoyal,
        foregroundColor: Colors.white,
      ),
    );
  }

  void _quickChallenge(Map friend) {
    showModalBottomSheet(context: context, builder: (c) => Container(
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('تحدي ${friend['name']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        const SizedBox(height: 16),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final g in [
            ['trivia', '🧠 بنك المعلومات', Colors.purple],
            ['tictactoe', '❌ X-O', Colors.blue],
            ['word_chain', '🔗 الحبل', Colors.orange],
            ['letter_sort', '🔤 ترتيب الحروف', Colors.teal],
            ['bubble_shooter', '🫧 قاذفة الفقاعات', Colors.pink],
          ])
            PressScale(onTap: () { Navigator.pop(c); _challengeFriend(g[0] as String, g[1] as String); }, child: Container(
              width: 150, padding: const EdgeInsets.symmetric(vertical: 16), decoration: BoxDecoration(color: (g[2] as Color).withOpacity(0.85), borderRadius: BorderRadius.circular(16), border: Border.all(color: kGoldLight)),
              child: Column(children: [Text(g[1] as String, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)), const SizedBox(height: 4), const Text('تحدي', style: TextStyle(color: Colors.white70, fontSize: 11))],
            )),
        ]),
        const SizedBox(height: 16),
      ]),
    ));
  }

  void _deleteFriend(int index) {
    showDialog(context: context, builder: (c) => AlertDialog(
      title: const Text('حذف الصديق'), content: const Text('هل أنت متأكد؟'), actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
        TextButton(onPressed: () { setState(() => LocalStore.contacts.removeAt(index)); LocalStore.save(); Navigator.pop(c); }, child: const Text('حذف', style: TextStyle(color: Colors.red))),
      ],
    ));
  }

  void _challengeFriend(String gameType, String gameName) async {
    if (LocalStore.contacts.isEmpty) { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أضف أصدقاء أولاً!'))); return; }
    final friend = await showModalBottomSheet<Map>(context: context, isScrollControlled: true, builder: (c) => DraggableScrollableSheet(
      initialChildSize: 0.6, minChildSize: 0.4, maxChildSize: 0.9, builder: (_, controller) => Container(
        padding: const EdgeInsets.all(20), decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        child: Column(children: [
          Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 16),
          Text('اختر صديقاً لتحديه في $gameName', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          const SizedBox(height: 16),
          Expanded(child: ListView(controller: controller, children: [
            for (final f in LocalStore.contacts)
              ListTile(leading: CircleAvatar(backgroundColor: kRoyal, child: Text(f['name']?[0] ?? '?', style: const TextStyle(color: Colors.white))), title: Text(f['name'] ?? 'صديق'), subtitle: Text(f['friend_number'] ?? ''), onTap: () => Navigator.pop(c, f)),
          ])),
        ]),
      ),
    ));
    if (friend != null) {
      final challenge = await ApiClient.createChallenge(challengerNumber: LocalStore.personalNumber, challengedNumber: friend['friend_number'], gameType: gameType);
      if (!mounted) return;
      _goToGame(challenge, true, friend['name']);
    }
  }

  void _goToGame(Map<String, dynamic> c, bool isChallenger, String oppName) {
    Widget screen;
    String challengeId = c['id'].toString();
    String oppNumber = isChallenger ? c['challenged_number'] : c['challenger_number'];
    switch (c['game_type']) {
      case 'tictactoe': screen = TicTacToeMultiplayer(challengeId: challengeId, isChallenger: isChallenger, opponentNumber: oppNumber, opponentName: oppName); break;
      case 'trivia': screen = TriviaMultiplayer(challengeId: challengeId, isChallenger: isChallenger, opponentNumber: oppNumber, opponentName: oppName); break;
      case 'word_chain': screen = WordChainMultiplayer(challengeId: challengeId, isChallenger: isChallenger, opponentNumber: oppNumber, opponentName: oppName); break;
      case 'letter_sort': screen = LetterSortMultiplayer(challengeId: challengeId, isChallenger: isChallenger, opponentNumber: oppNumber, opponentName: oppName); break;
      case 'bubble_shooter': screen = BubbleShooterMultiplayer(challengeId: challengeId, isChallenger: isChallenger, opponentNumber: oppNumber, opponentName: oppName); break;
      default: return;
    }
    Navigator.push(context, iqRoute(screen));
  }
}

// ===================== نقطة البداية =====================
class ShlonkumApp extends StatelessWidget {
  const ShlonkumApp({super.key});
  @override Widget build(BuildContext context) => const MaterialApp(debugShowCheckedModeBanner: false, home: Screen4Contacts());
}
