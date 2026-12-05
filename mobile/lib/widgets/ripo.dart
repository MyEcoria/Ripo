import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Humeurs de la mascotte (mêmes que frontend/src/ui.tsx).
enum Mood { happy, duel, win, think, oops }

/// Ripo, la mascotte, dessinée à la main sur un repère de 200 x 200.
class Ripo extends StatelessWidget {
  /// Crée la mascotte.
  const Ripo({super.key, this.mood = Mood.happy, this.size = 76});

  final Mood mood;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: RipoPainter(mood)),
  );
}

/// Peintre de Ripo : corps commun, l'humeur change visage, bras et décor.
class RipoPainter extends CustomPainter {
  /// Crée le peintre pour une humeur.
  const RipoPainter(this.mood);

  final Mood mood;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 200, size.height / 200);
    final c = _Pen(canvas);
    if (mood == Mood.win) _confetti(c);
    c.path(_crown(), Palette.yellow, stroke: 4);
    c.path(_tail(), Palette.violet, stroke: 4);
    _arms(c);
    c.ellipse(100, 110, 66, 70, Palette.violet, stroke: 4);
    c.ellipse(100, 152, 36, 26, Palette.lavender);
    c.line(_curve(44, 88, 48, 62, 70, 52), const Color(0x66FFFFFF), 6);
    c.ellipse(72, 180, 22, 11, Palette.violet, stroke: 4);
    c.ellipse(128, 180, 22, 11, Palette.violet, stroke: 4);
    _face(c);
  }

  @override
  bool shouldRepaint(RipoPainter old) => old.mood != mood;

  void _confetti(_Pen c) {
    c.ellipse(28, 22, 6, 6, Palette.yellow);
    c.ellipse(176, 14, 5, 5, Palette.pink);
    c.ellipse(192, 46, 4, 4, Palette.yellow);
    c.ellipse(8, 50, 4, 4, Palette.blue);
    c.square(152, 36, 9, 20, Palette.blue);
    c.square(40, 6, 9, -20, Palette.pink);
  }

  Path _crown() => Path()
    ..moveTo(62, 60)
    ..lineTo(72, 28)
    ..lineTo(88, 48)
    ..lineTo(100, 22)
    ..lineTo(112, 48)
    ..lineTo(128, 28)
    ..lineTo(138, 60)
    ..close();

  Path _tail() => Path()
    ..moveTo(160, 130)
    ..quadraticBezierTo(188, 128, 196, 152)
    ..quadraticBezierTo(190, 168, 170, 160)
    ..quadraticBezierTo(178, 148, 158, 150)
    ..close();

  Path _curve(double x0, double y0, double cx, double cy, double x1, double y1) => Path()
    ..moveTo(x0, y0)
    ..quadraticBezierTo(cx, cy, x1, y1);

  void _arms(_Pen c) {
    const v = Palette.violet;
    switch (mood) {
      case Mood.duel:
        c.ellipse(32, 124, 12, 8, v, stroke: 4, rot: 30);
        c.ellipse(184, 78, 14, 10, v, stroke: 4, rot: -50);
      case Mood.win:
        c.ellipse(22, 78, 14, 10, v, stroke: 4, rot: -55);
        c.ellipse(178, 78, 14, 10, v, stroke: 4, rot: 55);
      case Mood.oops:
        c.ellipse(32, 136, 12, 8, v, stroke: 4, rot: 60);
        c.ellipse(168, 136, 12, 8, v, stroke: 4, rot: -60);
      case Mood.happy || Mood.think:
        c.ellipse(32, 124, 12, 8, v, stroke: 4, rot: 30);
        c.ellipse(168, 124, 12, 8, v, stroke: 4, rot: -30);
    }
  }

  void _cheeks(_Pen c, double y, {double x = 58, int alpha = 255}) {
    final color = Palette.pink.withAlpha(alpha);
    c.ellipse(x, y, 10, 7, color);
    c.ellipse(200 - x, y, 10, 7, color);
  }

  void _eyes(_Pen c, double y, double ry, double glint, double glintR, {double dx = 3}) {
    c.ellipse(76, y, 10, ry, Palette.ink);
    c.ellipse(124, y, 10, ry, Palette.ink);
    c.ellipse(76 + dx, y - glint, glintR, glintR, Colors.white);
    c.ellipse(124 + dx, y - glint, glintR, glintR, Colors.white);
  }

  void _nose(_Pen c, double y) {
    c.ellipse(92, y, 2.5, 3.5, Palette.ink);
    c.ellipse(108, y, 2.5, 3.5, Palette.ink);
  }

  /// Bouche ouverte avec langue et deux dents (`teeth` = départs x, y, largeur, hauteur).
  void _openMouth(_Pen c, Path mouth, Path tongue, List<List<double>> teeth) {
    c.path(mouth, Palette.ink, stroke: 4);
    c.path(tongue, Palette.heart);
    for (final [x, y, w, h] in teeth) {
      c.path(
        Path()
          ..moveTo(x, y)
          ..lineTo(x + w / 2, y + h)
          ..lineTo(x + w, y)
          ..close(),
        Colors.white,
      );
    }
  }

  void _face(_Pen c) {
    switch (mood) {
      case Mood.duel:
        _cheeks(c, 108);
        _eyes(c, 86, 12, 5, 3.5);
        c.line(
          Path()
            ..moveTo(58, 66)
            ..lineTo(92, 76),
          Palette.ink,
          6,
        );
        c.line(
          Path()
            ..moveTo(142, 66)
            ..lineTo(108, 76),
          Palette.ink,
          6,
        );
        _nose(c, 98);
        c.line(_curve(80, 114, 100, 130, 122, 108), Palette.ink, 5);
      case Mood.win:
        _cheeks(c, 106, x: 56);
        c.line(_curve(62, 84, 76, 66, 90, 84), Palette.ink, 6);
        c.line(_curve(110, 84, 124, 66, 138, 84), Palette.ink, 6);
        _nose(c, 94);
        _winMouth(c);
      case Mood.think:
        _cheeks(c, 106);
        _eyes(c, 84, 14, 7, 4, dx: 4);
        c.line(_curve(62, 68, 76, 62, 90, 70), Palette.ink, 5);
        c.line(_curve(110, 64, 124, 52, 138, 60), Palette.ink, 5);
        _nose(c, 98);
        c.line(_curve(90, 118, 100, 110, 112, 116), Palette.ink, 5);
        c.text('?', 148, 46, 46);
      case Mood.oops:
        _cheeks(c, 108, alpha: 178);
        _eyes(c, 88, 13, 6, 4, dx: 3);
        c.line(
          Path()
            ..moveTo(60, 76)
            ..lineTo(90, 66),
          Palette.ink,
          5,
        );
        c.line(
          Path()
            ..moveTo(110, 66)
            ..lineTo(140, 76),
          Palette.ink,
          5,
        );
        _nose(c, 100);
        c.line(_curve(86, 126, 100, 112, 114, 126), Palette.ink, 5);
        c.path(
          Path()
            ..moveTo(66, 110)
            ..quadraticBezierTo(58, 124, 66, 130)
            ..quadraticBezierTo(74, 124, 66, 110)
            ..close(),
          Palette.blue,
          stroke: 2.5,
        );
      case Mood.happy:
        _cheeks(c, 106);
        _eyes(c, 80, 14, 6, 3.5);
        _nose(c, 92);
        _happyMouth(c);
    }
  }

  void _winMouth(_Pen c) {
    final mouth = Path()
      ..moveTo(78, 102)
      ..quadraticBezierTo(100, 152, 122, 102)
      ..close();
    final tongue = Path()
      ..moveTo(90, 126)
      ..quadraticBezierTo(100, 116, 110, 126)
      ..quadraticBezierTo(100, 140, 90, 126)
      ..close();
    _openMouth(c, mouth, tongue, [
      [84, 104, 12, 8],
      [104, 104, 12, 8],
    ]);
  }

  void _happyMouth(_Pen c) {
    final mouth = Path()
      ..moveTo(82, 106)
      ..quadraticBezierTo(100, 136, 118, 106)
      ..close();
    final tongue = Path()
      ..moveTo(92, 120)
      ..quadraticBezierTo(100, 112, 108, 120)
      ..quadraticBezierTo(100, 130, 92, 120)
      ..close();
    _openMouth(c, mouth, tongue, [
      [87, 108, 10, 7],
      [103, 108, 10, 7],
    ]);
  }
}

/// Petit outil de dessin : formes pleines avec contour encre optionnel.
class _Pen {
  _Pen(this.canvas);

  final Canvas canvas;

  Paint _fill(Color color) => Paint()..color = color;

  Paint _outline(double width) => Paint()
    ..color = Palette.ink
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeJoin = StrokeJoin.round;

  void ellipse(double cx, double cy, double rx, double ry, Color color, {double stroke = 0, double rot = 0}) {
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(rot * math.pi / 180);
    final rect = Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2);
    canvas.drawOval(rect, _fill(color));
    if (stroke > 0) canvas.drawOval(rect, _outline(stroke));
    canvas.restore();
  }

  void square(double x, double y, double side, double rot, Color color) {
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(rot * math.pi / 180);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, side, side), const Radius.circular(2)),
      _fill(color),
    );
    canvas.restore();
  }

  void path(Path p, Color color, {double stroke = 0}) {
    canvas.drawPath(p, _fill(color));
    if (stroke > 0) canvas.drawPath(p, _outline(stroke));
  }

  void line(Path p, Color color, double width) {
    canvas.drawPath(
      p,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  void text(String s, double x, double y, double fontSize) {
    TextPainter paint(Paint p) => TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w800, foreground: p),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final at = Offset(x, y - fontSize * 0.8);
    paint(_outline(8)).paint(canvas, at);
    paint(_fill(Palette.yellow)).paint(canvas, at);
  }
}
