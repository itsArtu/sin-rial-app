part of 'main.dart';

abstract final class RialMotion {
  static const press = Duration(milliseconds: 120);
  static const control = Duration(milliseconds: 180);
  static const navigation = Duration(milliseconds: 240);
  static const exit = Duration(milliseconds: 180);
  static const tabExit = Duration(milliseconds: 72);
  static const tabEnter = Duration(milliseconds: 168);
  static const curve = Curves.easeOutCubic;
  static const reverseCurve = Curves.easeInOutCubic;

  static Duration duration(BuildContext context, Duration value) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : value;
}

class FrostedSurface extends StatelessWidget {
  const FrostedSurface({super.key, required this.child, this.radius = 0});
  final Widget child;
  final double radius;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: BackdropFilter(
      enabled:
          !MediaQuery.highContrastOf(context) &&
          !MediaQuery.disableAnimationsOf(context),
      filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: child,
    ),
  );
}

Color foregroundOn(Color color) => color.computeLuminance() > .179
    ? CupertinoColors.black
    : CupertinoColors.white;

class ChartReveal extends StatelessWidget {
  const ChartReveal({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 650),
    curve: Curves.easeOutCubic,
    child: child,
    builder: (_, value, child) =>
        ClipRect(clipper: _ChartClip(value), child: child),
  );
}

class _ChartClip extends CustomClipper<Rect> {
  const _ChartClip(this.progress);
  final double progress;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * progress, size.height);
  @override
  bool shouldReclip(_ChartClip oldClipper) => progress != oldClipper.progress;
}

class RevealMotion extends StatelessWidget {
  const RevealMotion({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: RialMotion.navigation,
      curve: RialMotion.curve,
      child: RepaintBoundary(child: child),
      builder: (_, value, child) =>
          Transform.translate(offset: Offset(0, 6 * (1 - value)), child: child),
    );
  }
}

class RialMotionTransition extends StatefulWidget {
  const RialMotionTransition({
    super.key,
    required this.animation,
    required this.child,
    this.offset = const Offset(0, .045),
    this.fade = true,
  });

  final Animation<double> animation;
  final Widget child;
  final Offset offset;
  final bool fade;

  @override
  State<RialMotionTransition> createState() => _RialMotionTransitionState();
}

class _RialMotionTransitionState extends State<RialMotionTransition> {
  late CurvedAnimation _curve;
  late Animation<Offset> _position;

  void _attach() {
    _curve = CurvedAnimation(
      parent: widget.animation,
      curve: RialMotion.curve,
      reverseCurve: RialMotion.reverseCurve,
    );
    _position = Tween(begin: widget.offset, end: Offset.zero).animate(_curve);
  }

  @override
  void initState() {
    super.initState();
    _attach();
  }

  @override
  void didUpdateWidget(covariant RialMotionTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation ||
        oldWidget.offset != widget.offset) {
      _curve.dispose();
      _attach();
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    final slide = SlideTransition(
      position: _position,
      child: RepaintBoundary(child: widget.child),
    );
    return widget.fade ? FadeTransition(opacity: _curve, child: slide) : slide;
  }
}

Widget softSheetTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) => RialMotionTransition(animation: animation, child: child);

class PressFeedback extends StatefulWidget {
  const PressFeedback({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  State<PressFeedback> createState() => _PressFeedbackState();
}

class _PressFeedbackState extends State<PressFeedback> {
  bool pressed = false;

  void setPressed(bool value) {
    if (pressed != value) setState(() => pressed = value);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: widget.onTap != null,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: widget.onTap == null ? null : (_) => setPressed(true),
      onTapUp: widget.onTap == null ? null : (_) => setPressed(false),
      onTapCancel: () => setPressed(false),
      child: AnimatedScale(
        scale: pressed && !MediaQuery.disableAnimationsOf(context) ? .985 : 1,
        duration: RialMotion.duration(context, RialMotion.press),
        curve: RialMotion.curve,
        child: widget.child,
      ),
    ),
  );
}
