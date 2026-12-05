Widget _snake(double maxW) {
  const s = 30.0;
  const flatW = s * 2;
  const gap = 2.0;
  const rowH = s * 2;

  double x = 0;
  int row = 0;
  int dir = 1; // 1 = يمين، -1 = يسار
  double maxX = 0;
  int maxRow = 0;
  final widgets = <Widget>[];

  for (var ci = 0; ci < _chain.length; ci++) {
    final t = _chain[ci];
    final isDouble = t[0] == t[1];
    final top = row * rowH;

    final needTurn = !isDouble &&
        ((dir == 1 && x > 0 && x + flatW > maxW) ||
            (dir == -1 && x < maxW && x - flatW < 0));

    if (needTurn) {
      // قطعة الالتفاف: CustomPaint مباشرة بارتفاع 3s
      // حتى لا تتقلص لـ 2s مثل DominoTileW
      // تبدي من top + s/2، وخط الفصل مالها على حدود الصف
      final left = dir == 1 ? x : x - s;

      widgets.add(Positioned(
        left: left,
        top: top + s / 2,
        width: s,
        height: s * 3,
        child: CustomPaint(
          painter: _DominoPainter(t[0], t[1], true),
        ),
      ));

      maxX = max(maxX, left + s);
      row += 1;
      maxRow = max(maxRow, row);
      dir = -dir;

      x = dir == -1 ? left : left + s;
      continue;
    }

    if (isDouble) {
      // الدوبل: عمودي بنص السطر
      // أبعاد Positioned مطابقة تماماً لـ DominoTileW
      // width = s ، height = 2s
      final w = s;
      final left = dir == 1 ? x : x - w;
      widgets.add(Positioned(
        left: left,
        top: top,
        width: w,
        height: rowH,
        child: DominoTileW(t[0], t[1], s: s, vertical: true),
      ));
      x = dir == 1 ? left + w + gap : left - gap;
      maxX = max(maxX, left + w);
      maxRow = max(maxRow, row);
      continue;
    }

    // قطعة عادية أفقية، منتصفة بنص الصف
    // قلب a و b من نمشي يسار
    final left = dir == 1 ? x : x - flatW;
    final a = dir == 1 ? t[0] : t[1];
    final b = dir == 1 ? t[1] : t[0];

    widgets.add(Positioned(
      left: left,
      top: top + s / 2,
      width: flatW - gap,
      height: s,
      child: DominoTileW(a, b, s: s, vertical: false),
    ));

    x = dir == 1 ? left + flatW + gap : left - gap;
    maxX = max(maxX, left + flatW);
    maxRow = max(maxRow, row);
  }

  // ارتفاع الحاوية يكفي دائماً:
  // أسفل آخر التفاف = (row * 2 + 3.5) * s
  // ارتفاع الحاوية = (row * 2 + 4) * s
  // يعني يبقى 0.5s فراغ، ما يصير قص
  return SizedBox(
    width: maxW,
    height: (maxRow + 1) * rowH,
    child: Stack(children: widgets),
  );
}
