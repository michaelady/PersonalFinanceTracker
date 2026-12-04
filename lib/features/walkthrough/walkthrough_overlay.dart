import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../theme/zentho_colors.dart';
import 'walkthrough_steps.dart';

/// Coach mark over the real UI. A missing or off-screen target becomes a card.
class WalkthroughOverlay extends StatefulWidget {
  const WalkthroughOverlay({
    super.key,
    required this.step,
    required this.index,
    required this.count,
    required this.targetKey,
    required this.onNext,
    required this.onBack,
    required this.onSkip,
  });

  final WalkthroughStep step;
  final int index;
  final int count;
  final GlobalKey? targetKey;
  final VoidCallback onNext;
  final VoidCallback onBack;
  final VoidCallback onSkip;

  @override
  State<WalkthroughOverlay> createState() => _WalkthroughOverlayState();
}

class _WalkthroughOverlayState extends State<WalkthroughOverlay> {
  final _focus = FocusNode(debugLabel: 'walkthrough');
  Rect? _hole;

  @override
  void initState() {
    super.initState();
    _scheduleMeasure();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void didUpdateWidget(WalkthroughOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index ||
        oldWidget.targetKey != widget.targetKey) {
      _scheduleMeasure();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final next = _readHole();
      if (next != _hole) setState(() => _hole = next);
    });
  }

  Rect? _readHole() {
    final targetContext = widget.targetKey?.currentContext;
    if (targetContext == null) return null;
    final box = targetContext.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (rect.width < 2 || rect.height < 2) return null;
    final screen = MediaQuery.sizeOf(context);
    final bounds = Offset.zero & screen;
    if (!bounds.overlaps(rect)) return null;
    final visible = rect.intersect(bounds);
    if (visible.width < rect.width * 0.5 ||
        visible.height < rect.height * 0.5) {
      return null;
    }
    return rect.inflate(8);
  }

  Widget _titleRow(BuildContext context, int n) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            widget.step.title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: ZenthoColors.ink),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '$n/${widget.count}',
          style: Theme.of(
            context,
          ).textTheme.labelLarge?.copyWith(color: ZenthoColors.inkMuted),
        ),
      ],
    );
  }

  Widget _actions() {
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: 4,
      runSpacing: 4,
      children: [
        TextButton(onPressed: widget.onSkip, child: const Text('Skip')),
        TextButton(
          onPressed: widget.index == 0 ? null : widget.onBack,
          child: const Text('Back'),
        ),
        FilledButton(
          key: const Key('walkthrough-forward'),
          onPressed: widget.onNext,
          child: Text(widget.index == widget.count - 1 ? 'Done' : 'Next'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.index + 1;
    final spotlight = _hole != null;
    final label = spotlight
        ? 'Walkthrough spotlight, step $n of ${widget.count}'
        : 'Walkthrough card, step $n of ${widget.count}';
    final size = MediaQuery.sizeOf(context);
    final maxWidth = math.min(420.0, math.max(0.0, size.width - 24));

    return Positioned.fill(
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.escape): widget.onSkip,
          const SingleActivator(LogicalKeyboardKey.arrowRight): widget.onNext,
          const SingleActivator(LogicalKeyboardKey.arrowLeft): widget.onBack,
        },
        child: Focus(
          focusNode: _focus,
          autofocus: true,
          child: Semantics(
            namesRoute: true,
            container: true,
            explicitChildNodes: true,
            label: label,
            child: Stack(
              key: const Key('walkthrough-overlay'),
              children: [
                const Positioned.fill(
                  child: AbsorbPointer(child: SizedBox.expand()),
                ),
                Positioned.fill(
                  child: CustomPaint(
                    painter: _ScrimPainter(hole: _hole),
                    child: const SizedBox.expand(),
                  ),
                ),
                CustomSingleChildLayout(
                  delegate: _CardLayoutDelegate(hole: _hole),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: maxWidth,
                      maxHeight: math.max(120, size.height - 16),
                    ),
                    child: Material(
                      color: Colors.white,
                      elevation: 8,
                      borderRadius: BorderRadius.circular(16),
                      clipBehavior: Clip.antiAlias,
                      child: size.height < 520
                          ? SizedBox(
                              width: maxWidth,
                              height: math.max(120, size.height - 16),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  14,
                                  16,
                                  12,
                                ),
                                child: Column(
                                  children: [
                                    _titleRow(context, n),
                                    const SizedBox(height: 8),
                                    Expanded(
                                      child: SingleChildScrollView(
                                        child: Text(
                                          widget.step.body,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodyMedium,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    _actions(),
                                  ],
                                ),
                              ),
                            )
                          : ListView(
                              shrinkWrap: true,
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                14,
                                16,
                                12,
                              ),
                              children: [
                                _titleRow(context, n),
                                const SizedBox(height: 8),
                                Text(
                                  widget.step.body,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                const SizedBox(height: 12),
                                _actions(),
                              ],
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ScrimPainter extends CustomPainter {
  _ScrimPainter({required this.hole});

  final Rect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRect(Offset.zero & size);
    if (hole != null) {
      path.addRRect(RRect.fromRectAndRadius(hole!, const Radius.circular(12)));
      path.fillType = PathFillType.evenOdd;
    }
    canvas.drawPath(path, Paint()..color = const Color(0xCC1C2B2B));
    if (hole != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(hole!, const Radius.circular(12)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = ZenthoColors.tealSoft,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ScrimPainter oldDelegate) =>
      oldDelegate.hole != hole;
}

class _CardLayoutDelegate extends SingleChildLayoutDelegate {
  _CardLayoutDelegate({required this.hole});

  final Rect? hole;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    return BoxConstraints(
      maxWidth: math.min(420, math.max(0, constraints.maxWidth - 24)),
      maxHeight: math.max(0, constraints.maxHeight - 16),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    if (hole == null) {
      return Offset(
        (size.width - childSize.width) / 2,
        (size.height - childSize.height) / 2,
      );
    }
    const gap = 12.0;
    final left = (hole!.center.dx - childSize.width / 2).clamp(
      12.0,
      math.max(12.0, size.width - childSize.width - 12),
    );
    final below = hole!.bottom + gap;
    final above = hole!.top - gap - childSize.height;
    double top;
    if (below + childSize.height <= size.height - 12) {
      top = below;
    } else if (above >= 12) {
      top = above;
    } else {
      top = ((size.height - childSize.height) / 2).clamp(
        8.0,
        math.max(8.0, size.height - childSize.height - 8),
      );
    }
    top = top.clamp(8.0, math.max(8.0, size.height - childSize.height - 8));
    return Offset(left.toDouble(), top);
  }

  @override
  bool shouldRelayout(covariant _CardLayoutDelegate oldDelegate) =>
      oldDelegate.hole != hole;
}
