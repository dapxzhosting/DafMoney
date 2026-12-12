import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class SpeedDialAction {
  const SpeedDialAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
}

class SpeedDialFab extends StatefulWidget {
  const SpeedDialFab({
    super.key,
    required this.open,
    required this.extended,
    required this.onToggle,
    required this.actions,
    this.label = 'Transaksi',
  });

  final bool open;
  final bool extended;
  final VoidCallback onToggle;
  final List<SpeedDialAction> actions;
  final String label;

  @override
  State<SpeedDialFab> createState() => _SpeedDialFabState();
}

class _SpeedDialFabState extends State<SpeedDialFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
    reverseDuration: const Duration(milliseconds: 260),
    value: widget.open ? 1 : 0,
  );

  @override
  void didUpdateWidget(SpeedDialFab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.open == oldWidget.open) return;
    widget.open ? _controller.forward() : _controller.reverse();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _action(BuildContext context, int i) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final action = widget.actions[i];
    final start = (widget.actions.length - 1 - i) * 0.14;
    final animation = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, start + 0.72, curve: Curves.easeOutCubic),
    );
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.6),
          end: Offset.zero,
        ).animate(animation),
        child: ScaleTransition(
          alignment: Alignment.centerRight,
          scale: Tween<double>(begin: 0.85, end: 1).animate(animation),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14, right: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Material(
                  color: cs.surfaceContainerHighest,
                  elevation: 3,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    child: Text(
                      action.label,
                      style: tt.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FloatingActionButton.small(
                  heroTag: null,
                  elevation: 3,
                  backgroundColor: action.color,
                  foregroundColor: Colors.white,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    action.onTap();
                  },
                  child: Icon(action.icon),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < widget.actions.length; i++)
          IgnorePointer(
            ignoring: !widget.open,
            child: ExcludeSemantics(
              excluding: !widget.open,
              child: _action(context, i),
            ),
          ),
        FloatingActionButton.extended(
          heroTag: null,
          extendedPadding: const EdgeInsets.symmetric(horizontal: 16),
          extendedIconLabelSpacing: 0,
          tooltip: widget.open ? 'Tutup' : widget.label,
          onPressed: () {
            HapticFeedback.selectionClick();
            widget.onToggle();
          },
          icon: RotationTransition(
            turns: Tween<double>(begin: 0, end: 0.125).animate(
              CurvedAnimation(
                parent: _controller,
                curve: Curves.easeInOutCubic,
              ),
            ),
            child: const Icon(Icons.add_rounded),
          ),
          label: AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOutCubic,
            alignment: Alignment.centerLeft,
            child: widget.extended
                ? const Padding(
                    padding: EdgeInsets.only(left: 10),
                    child: Text('Tutup'),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}
