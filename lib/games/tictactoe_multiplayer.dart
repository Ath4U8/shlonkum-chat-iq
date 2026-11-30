import 'package:flutter/material.dart';
import '../mam.dart';
import 'multiplayer_game_screen.dart';

class TicTacToeMultiplayer extends MultiplayerGameScreen {
  const TicTacToeMultiplayer({
    super.key,
    required super.challengeId,
    required super.isChallenger,
    required super.opponentNumber,
    required super.opponentName,
    super.opponentPhoto,
  });

  @override
  State<TicTacToeMultiplayer> createState() => _TicTacToeMultiplayerState();
}

class _TicTacToeMultiplayerState extends MultiplayerGameScreenState<TicTacToeMultiplayer> {
  List<String> _board = List.filled(9, '');
  String _winner = '';
  bool _isMyTurn = false;

  @override
  void onChallengeUpdated(Map<String, dynamic> data) {
    final gameData = data['game_data'] as Map<String, dynamic>;
    if (gameData.containsKey('board')) {
      _board = List<String>.from(gameData['board']);
    }
    _isMyTurn = data['current_turn'] == LocalStore.personalNumber;
    _winner = data['winner_number'] ?? '';
    
    if (_winner.isNotEmpty && _winner != 'draw') {
       // عرض رسالة الفوز إذا انتهت اللعبة
    }
  }

  void _onCellTap(int index) {
    if (!_isMyTurn || _board[index].isNotEmpty || _winner.isNotEmpty) return;

    final myMark = widget.isChallenger ? 'X' : 'O';
    final newBoard = List<String>.from(_board);
    newBoard[index] = myMark;

    final winLine = _checkWinner(newBoard);
    String? winnerNum;
    if (winLine != null) {
      winnerNum = LocalStore.personalNumber;
    } else if (!newBoard.contains('')) {
      winnerNum = 'draw';
    }

    final nextTurn = widget.opponentNumber;

    // إرسال الحركة للسيرفر
    if (winnerNum != null) {
      ApiClient.finishChallenge(
        challengeId: widget.challengeId,
        winnerNumber: winnerNum,
        finalGameData: {'board': newBoard},
      );
    } else {
      sendMove(
        {'index': index, 'mark': myMark},
        {'board': newBoard},
        nextTurn,
      );
    }
  }

  List<int>? _checkWinner(List<String> b) {
    const wins = [
      [0, 1, 2], [3, 4, 5], [6, 7, 8], // أفقي
      [0, 3, 6], [1, 4, 7], [2, 5, 8], // عمودي
      [0, 4, 8], [2, 4, 6]             // قطري
    ];
    for (final w in wins) {
      if (b[w[0]].isNotEmpty && b[w[0]] == b[w[1]] && b[w[0]] == b[w[2]]) return w;
    }
    return null;
  }

  @override
  Widget buildGameContent(BuildContext context, Map<String, dynamic> challenge) {
    return Scaffold(
      backgroundColor: kNight,
      appBar: iqAppBar(
        title: Text('تحدي X - O ضد ${widget.opponentName}'),
      ),
      body: Stack(
        children: [
          const GeoPattern(color: Color(0x14F3D98B), cell: 54),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildPlayerInfo(),
              const SizedBox(height: 30),
              _buildBoard(),
              const SizedBox(height: 30),
              _buildStatus(),
            ],
          ),
          if (_winner.isNotEmpty) _buildResultOverlay(),
        ],
      ),
    );
  }

  Widget _buildPlayerInfo() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _playerBadge(LocalStore.name, widget.isChallenger ? 'X' : 'O', true),
          const Text('V S', style: TextStyle(color: kGold, fontWeight: FontWeight.bold, fontSize: 20)),
          _playerBadge(widget.opponentName, widget.isChallenger ? 'O' : 'X', false),
        ],
      ),
    );
  }

  Widget _playerBadge(String name, String mark, bool isMe) {
    final active = (isMe && _isMyTurn) || (!isMe && !_isMyTurn);
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: active ? kGold : Colors.transparent, width: 2),
          ),
          child: CircleAvatar(
            radius: 30,
            backgroundColor: kRoyal,
            child: Text(mark, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
          ),
        ),
        const SizedBox(height: 5),
        Text(name, style: TextStyle(color: active ? kGold : Colors.white70, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildBoard() {
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        margin: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: kGold.withOpacity(0.3)),
        ),
        child: GridView.builder(
          padding: const EdgeInsets.all(10),
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          itemCount: 9,
          itemBuilder: (c, i) => _buildCell(i),
        ),
      ),
    );
  }

  Widget _buildCell(int i) {
    final val = _board[i];
    return GestureDetector(
      onTap: () => _onCellTap(i),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.1),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: kGold.withOpacity(0.2)),
        ),
        child: Center(
          child: Text(
            val,
            style: TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.bold,
              color: val == 'X' ? kTurquoise : kGold,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatus() {
    String text = _isMyTurn ? 'دورك الآن.. فكر جيداً!' : 'انتظر دور صديقك..';
    if (_winner.isNotEmpty) text = 'انتهت اللعبة!';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: BoxDecoration(
        color: kGold.withOpacity(0.1),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: kGold.withOpacity(0.5)),
      ),
      child: Text(
        text,
        style: const TextStyle(color: kGold, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildResultOverlay() {
    bool win = _winner == LocalStore.personalNumber;
    bool draw = _winner == 'draw';
    return Container(
      color: Colors.black87,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              draw ? 'تعادل!' : (win ? 'مبروووك الفوز!' : 'حظ أوفر المرة القادمة'),
              style: TextStyle(color: win ? kTurquoise : kGold, fontSize: 32, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(backgroundColor: kGold, foregroundColor: kNight),
              child: const Text('العودة للقائمة'),
            ),
          ],
        ),
      ),
    );
  }
}
