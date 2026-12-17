import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.onSubmit,
    this.length,
    this.minLength = 4,
    this.maxLength = 6,
    this.error,
    this.shake = 0,
    this.onInput,
    this.leftIcon,
    this.onLeft,
    this.enabled = true,
  });

  final ValueChanged<String> onSubmit;
  final int? length;
  final int minLength;
  final int maxLength;
  final String? error;
  final int shake;
  final VoidCallback? onInput;
  final IconData? leftIcon;
  final VoidCallback? onLeft;
  final bool enabled;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _pin = '';

  int get _max => widget.length ?? widget.maxLength;

  int get _needed => widget.length ?? widget.minLength;

  void _digit(String d) {
    if (!widget.enabled || _pin.length >= _max) return;
    HapticFeedback.selectionClick();
    setState(() => _pin += d);
    widget.onInput?.call();
    if (widget.length != null && _pin.length == widget.length) _submit();
  }

  void _back() {
    if (_pin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
    widget.onInput?.call();
  }

  void _submit() {
    if (!widget.enabled || _pin.length < _needed) return;
    final pin = _pin;
    setState(() => _pin = '');
    widget.onSubmit(pin);
  }

  Widget _key(
    BuildContext context, {
    required Widget child,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Material(
          color: cs.primary.withValues(alpha: onTap == null ? 0.03 : 0.09),
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            onLongPress: onLongPress,
            child: SizedBox(height: 62, child: Center(child: child)),
          ),
        ),
      ),
    );
  }

  Widget _digitKey(BuildContext context, String d) {
    return _key(
      context,
      onTap: () => _digit(d),
      child: Text(
        d,
        style: Theme.of(
          context,
        ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final dots = widget.length ?? math.max(widget.minLength, _pin.length);
    final hasError = widget.error != null;

    final dotsRow = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < dots; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutBack,
            width: 16,
            height: 16,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              color: i < _pin.length ? cs.primary : Colors.transparent,
              border: Border.all(
                color: hasError ? cs.error : cs.primary.withValues(alpha: 0.5),
                width: 2,
              ),
            ),
          ),
      ],
    );

    Widget leftKey() {
      if (widget.length == null) {
        return _key(
          context,
          onTap: _pin.length >= _needed ? _submit : null,
          child: Icon(
            Icons.check_rounded,
            color: _pin.length >= _needed ? cs.primary : cs.outlineVariant,
            size: 28,
          ),
        );
      }
      if (widget.leftIcon != null && widget.onLeft != null) {
        return _key(
          context,
          onTap: () {
            HapticFeedback.lightImpact();
            widget.onLeft!();
          },
          child: Icon(widget.leftIcon, color: cs.primary, size: 28),
        );
      }
      return const Expanded(child: SizedBox(height: 72));
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TweenAnimationBuilder<double>(
            key: ValueKey(widget.shake),
            tween: Tween(begin: widget.shake == 0 ? 1 : 0, end: 1),
            duration: const Duration(milliseconds: 420),
            builder: (_, t, child) => Transform.translate(
              offset: Offset(math.sin(t * math.pi * 6) * (1 - t) * 14, 0),
              child: child,
            ),
            child: dotsRow,
          ),
          SizedBox(
            height: 40,
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: Text(
                  widget.error ?? '',
                  key: ValueKey(widget.error),
                  textAlign: TextAlign.center,
                  style: tt.bodySmall?.copyWith(color: cs.error),
                ),
              ),
            ),
          ),
          for (final row in const [
            ['1', '2', '3'],
            ['4', '5', '6'],
            ['7', '8', '9'],
          ])
            Row(children: [for (final d in row) _digitKey(context, d)]),
          Row(
            children: [
              leftKey(),
              _digitKey(context, '0'),
              _key(
                context,
                onTap: _back,
                onLongPress: () {
                  HapticFeedback.mediumImpact();
                  setState(() => _pin = '');
                  widget.onInput?.call();
                },
                child: Icon(
                  Icons.backspace_outlined,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
