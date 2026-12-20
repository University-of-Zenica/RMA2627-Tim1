import '../components/profile_surface.dart';

import '../app/language.dart';

import 'package:flutter/material.dart';

import '../app/messages.dart';

import '../theme/colors.dart';
import 'login_screen.dart';
import 'register_screen.dart';

extension on BuildContext {
  Color get welcomeBackground => isDark ? Colors.black : Colors.white;
  Color get welcomeText => isDark ? Colors.white : Colors.black;
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.welcomeBackground,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 700;
            final gap = compact ? 12.0 : 20.0;
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, gap, 20, gap),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _BrandHeader(),
                      SizedBox(height: gap),
                      const Expanded(
                        flex: 5,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: 350,
                            height: 360,
                            child: _ItemPreviews(),
                          ),
                        ),
                      ),
                      SizedBox(height: gap),
                      Expanded(
                        flex: 4,
                        child: LayoutBuilder(
                          builder: (context, copyConstraints) => FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.bottomLeft,
                            child: SizedBox(
                              width: copyConstraints.maxWidth,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  LocalizedText(
                                    'Nešto ste izgubili?\nNešto ste pronašli?',
                                    'Lost something?\nFound something?',
                                    style: TextStyle(
                                      color: context.welcomeText,
                                      fontSize: compact ? 34 : 42,
                                      height: 1.02,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -1,
                                      fontFamily: 'Barlow Condensed',
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  LocalizedText(
                                    'Objavite za minut. Lostly poredi prijave izgubljenih i '
                                        'pronađenih predmeta i javi vam kad dvije liče '
                                        'na isti predmet.',
                                    'Post in a minute. Lostly compares lost and found reports '
                                        'and lets you know when two may describe the same item.',
                                    style: TextStyle(
                                      color: context.welcomeText,
                                      fontSize: 15,
                                      height: 1.45,
                                      fontFamily: 'Barlow',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: gap),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          foregroundColor: Colors.black,
                          backgroundColor: LostlyColors.signal,
                          minimumSize: Size.fromHeight(compact ? 48 : 56),
                        ),
                        onPressed: () => context.open(const RegisterScreen()),
                        child: const LocalizedText(
                          'Kreiraj račun',
                          'Create an account',
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: Size.fromHeight(compact ? 48 : 56),
                          backgroundColor: Colors.transparent,
                          foregroundColor: context.welcomeText,
                          side: BorderSide(color: context.welcomeText),
                        ),
                        onPressed: () => context.open(const LoginScreen()),
                        child: const LocalizedText(
                          'Već imam račun',
                          'I already have an account',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _BrandMark(),
        const SizedBox(width: 10),
        Text(
          'Lostly',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: context.welcomeText,
            fontSize: 28,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
            fontFamily: 'Barlow Condensed',
          ),
        ),
      ],
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -0.2,
      child: Container(
        width: 25,
        height: 34,
        decoration: BoxDecoration(
          color: LostlyColors.signal,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Align(
          alignment: const Alignment(0, -0.35),
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: LostlyColors.graphite,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

class _ItemPreviews extends StatelessWidget {
  const _ItemPreviews();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 340,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cardWidth = constraints.maxWidth * 0.76;
          final secondLeft = constraints.maxWidth * 0.23;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: 14,
                left: 0,
                width: cardWidth,
                child: Transform.rotate(
                  angle: -0.09,
                  child: _ItemCard(
                    status: context.tr('IZGUBLJENO', 'LOST'),
                    statusColor: LostlyColors.lost,
                    itemName: context.tr(
                      'Crni kožni novčanik',
                      'Black leather wallet',
                    ),
                    code: 'IZG-4K7Q',
                    height: 150,
                    itemLines: 1,
                  ),
                ),
              ),
              Positioned(
                top: 178,
                left: secondLeft,
                width: cardWidth,
                child: Transform.rotate(
                  angle: 0.085,
                  child: _ItemCard(
                    status: context.tr('PRONAĐENO', 'FOUND'),
                    statusColor: LostlyColors.found,
                    itemName: context.tr(
                      'Tamni novčanik,\nsmeđi kaiš',
                      'Dark wallet,\nbrown strap',
                    ),
                    code: 'PRN-8M21',
                    height: 160,
                    itemLines: 2,
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _MatchConnectorPainter(
                      color: context.isDark
                          ? LostlyColors.border
                          : LostlyColors.graphite,
                      cardWidth: cardWidth,
                      secondLeft: secondLeft,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 10,
                top: 294,
                child: _MatchPill(width: constraints.maxWidth * 0.84),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.status,
    required this.statusColor,
    required this.itemName,
    required this.code,
    required this.height,
    required this.itemLines,
  });

  final String status;
  final Color statusColor;
  final String itemName;
  final String code;
  final double height;
  final int itemLines;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: LostlyColors.canvas),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1C000000),
            blurRadius: 16,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(left: -20, top: height * 0.4, child: const _TicketNotch()),
          Positioned(
            right: -20,
            top: height * 0.4,
            child: const _TicketNotch(),
          ),
          Column(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: LostlyColors.itemIcon,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_outlined,
                        color: Color(0xFF74654F),
                        size: 31,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              status,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                                fontFamily: 'Barlow Condensed',
                              ),
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            itemName,
                            maxLines: itemLines,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: LostlyColors.graphite,
                              fontSize: 15,
                              height: 1.15,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'Barlow',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              const _StitchedDivider(),
              const SizedBox(height: 8),
              Text(
                code,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: LostlyColors.graphite,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  fontFamily: 'Barlow Condensed',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TicketNotch extends StatelessWidget {
  const _TicketNotch();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: context.welcomeBackground,
        shape: BoxShape.circle,
      ),
    );
  }
}

class _StitchedDivider extends StatelessWidget {
  const _StitchedDivider();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 2,
      width: double.infinity,
      child: CustomPaint(
        painter: _DashedDividerPainter(color: const Color(0xFFD5D9DC)),
      ),
    );
  }
}

class _MatchConnectorPainter extends CustomPainter {
  const _MatchConnectorPainter({
    required this.color,
    required this.cardWidth,
    required this.secondLeft,
  });

  final Color color;
  final double cardWidth;
  final double secondLeft;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(30, 48)
      ..cubicTo(5, 96, 20, 196, secondLeft + 20, 218);
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, paint);
    canvas.drawCircle(Offset(30, 48), 4, Paint()..color = LostlyColors.canvas);
    canvas.drawCircle(
      Offset(secondLeft + 20, 218),
      4,
      Paint()..color = LostlyColors.canvas,
    );
  }

  @override
  bool shouldRepaint(covariant _MatchConnectorPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.cardWidth != cardWidth ||
      oldDelegate.secondLeft != secondLeft;
}

class _DashedDividerPainter extends CustomPainter {
  const _DashedDividerPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    for (var x = 0.0; x < size.width; x += 5) {
      canvas.drawLine(Offset(x, 1), Offset(x + 2.5, 1), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _DashedDividerPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _MatchPill extends StatelessWidget {
  const _MatchPill({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFE79A),
        borderRadius: BorderRadius.circular(11),
        boxShadow: const [
          BoxShadow(
            color: Color(0x18000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          _LinkedRingsMark(),
          SizedBox(width: 9),
          Expanded(
            child: LocalizedText(
              '87% sličnosti, vjerovatno isti novčanik',
              '87% match, likely the same wallet',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: LostlyColors.graphite,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                fontFamily: 'Barlow',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinkedRingsMark extends StatelessWidget {
  const _LinkedRingsMark();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 20,
      height: 18,
      child: CustomPaint(
        painter: _LinkedRingsPainter(color: LostlyColors.graphite),
      ),
    );
  }
}

class _LinkedRingsPainter extends CustomPainter {
  const _LinkedRingsPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..isAntiAlias = true;
    canvas
      ..drawOval(Rect.fromLTWH(1, 4, 11, 10), paint)
      ..drawOval(Rect.fromLTWH(8, 4, 11, 10), paint);
  }

  @override
  bool shouldRepaint(covariant _LinkedRingsPainter oldDelegate) =>
      oldDelegate.color != color;
}
