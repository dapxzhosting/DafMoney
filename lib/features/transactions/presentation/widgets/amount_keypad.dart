import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AmountKeypad extends StatelessWidget {
  const AmountKeypad({
    super.key,
    required this.onDigits,
    required this.onBackspace,
    required this.onClear,
  });

  final ValueChanged<String> onDigits;
  final VoidCallback onBackspace;
  final VoidCallback onClear;

  Widget _key(
    BuildContext context, {
    required Widget child,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: Material(
          color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () {
              HapticFeedback.lightImpact();
              onTap();
            },
            onLongPress: onLongPress,
            child: SizedBox(height: 52, child: Center(child: child)),
          ),
        ),
      ),
    );
  }

  Widget _digit(BuildContext context, String label) {
    final style = Theme.of(context).textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
    );
    return _key(
      context,
      child: Text(label, style: style),
      onTap: () => onDigits(label),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(children: [for (final d in row) _digit(context, d)]),
        Row(
          children: [
            _digit(context, '000'),
            _digit(context, '0'),
            _key(
              context,
              child: const Icon(Icons.backspace_outlined),
              onTap: onBackspace,
              onLongPress: onClear,
            ),
          ],
        ),
      ],
    );
  }
}
