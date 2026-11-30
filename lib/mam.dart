// [الملف الكامل لـ mam.dart - النسخة النهائية مع مفاتيح Supabase محدثة]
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

class Screen4Contacts extends StatefulWidget {
  const Screen4Contacts({super.key});
  @override State<Screen4Contacts> createState() => _Screen4ContactsState();
}
class _Screen4ContactsState extends State<Screen4Contacts> with SingleTickerProviderStateMixin {
  late TabController _tab;
  @override void initState() { super.initState(); _tab = TabController(length: 3, vsync: this); }
  @override Widget build(BuildContext context) {
    return Scaffold(
      appBar: iqAppBar(title: const Text('شلونكم چات'), bottom: TabBar(controller: _tab, tabs: const [Tab(text: 'الأصدقاء'), Tab(text: 'المجموعات'), Tab(text: 'الألعاب')])),
      body: TabBarView(controller: _tab, children: [const Center(child: Text('الأصدقاء')), const Center(child: Text('المجموعات')), const GamesTab()]),
    );
  }
}

// ===================== تبويب الألعاب المحدث =====================
class GamesTab extends StatefulWidget {
  const GamesTab({super.key});
  @override State<GamesTab> createState() => _GamesTabState();
}

class _GamesTabState extends State<GamesTab> {
  List<Map<String, dynamic>> _pending = [];
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _checkChallenges();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _checkChallenges());
  }

  @override
  void dispose() { _timer?.cancel(); super.dispose(); }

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
      context: context,
      builder: (c) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text('اختر صديقاً لتحديه في $gameName', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const SizedBox(height: 10),
            Expanded(child: ListView(children: [
              for (final f in LocalStore.contacts)
                ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.person)),
                  title: Text(f['name'] ?? 'صديق'),
                  onTap: () => Navigator.pop(c, f),
                )
            ])),
          ],
        ),
      ),
    );

    if (friend != null) {
      final challenge = await ApiClient.createChallenge(
        challengerNumber: LocalStore.personalNumber,
        challengedNumber: friend['friend_number'],
        gameType: gameType
      );
      if (!mounted) return;
      _goToGame(challenge, true, friend['name']);
    }
  }

  void _goToGame(Map<String, dynamic> c, bool isChallenger, String oppName) {
    Widget screen;
    String challengeId = c['id'].toString();
    String oppNumber = isChallenger ? c['challenged_number'] : c['challenger_number'];

    switch (c['game_type']) {
      case 'tictactoe':
        screen = TicTacToeMultiplayer(
          challengeId: challengeId,
          isChallenger: isChallenger,
          opponentNumber: oppNumber,
          opponentName: oppName,
        );
        break;
      case 'trivia':
        screen = TriviaMultiplayer(
          challengeId: challengeId,
          isChallenger: isChallenger,
          opponentNumber: oppNumber,
          opponentName: oppName,
        );
        break;
      case 'word_chain':
        screen = WordChainMultiplayer(
          challengeId: challengeId,
          isChallenger: isChallenger,
          opponentNumber: oppNumber,
          opponentName: oppName,
        );
        break;
      case 'letter_sort':
        screen = LetterSortMultiplayer(
          challengeId: challengeId,
          isChallenger: isChallenger,
          opponentNumber: oppNumber,
          opponentName: oppName,
        );
        break;
      case 'bubble_shooter':
        screen = BubbleShooterMultiplayer(
          challengeId: challengeId,
          isChallenger: isChallenger,
          opponentNumber: oppNumber,
          opponentName: oppName,
        );
        break;
      default:
        return;
    }
    Navigator.push(context, iqRoute(screen));
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(15),
      children: [
        if (_pending.isNotEmpty) ...[
          const Text('تحديات بانتظارك!', style: TextStyle(fontWeight: FontWeight.bold, color: kRoyal)),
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
          const Divider(),
        ],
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
            _gameCard('💍', 'محيبس', 'خمّن واخفِ الخاتم', Colors.red, () {}),
          ],
        ),
      ],
    );
  }

  Widget _gameCard(String emoji, String title, String sub, Color color, VoidCallback onTap) {
    return PressScale(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(color: color.withOpacity(0.8), borderRadius: BorderRadius.circular(20), border: Border.all(color: kGoldLight, width: 2)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(emoji, style: const TextStyle(fontSize: 40)),
          Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
          Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          const SizedBox(height: 10),
          Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10)), child: const Text('تحدي صديق', style: TextStyle(color: Colors.white, fontSize: 10))),
        ]),
      ),
    );
  }
}

class ShlonkumApp extends StatelessWidget {
  const ShlonkumApp({super.key});
  @override Widget build(BuildContext context) => const MaterialApp(debugShowCheckedModeBanner: false, home: Screen4Contacts());
}
