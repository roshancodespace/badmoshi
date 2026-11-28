import 'package:material_ui/material_ui.dart';

SliderThemeData _expressiveSliderTheme(BuildContext context) {
  final theme = Theme.of(context);
  final cs = theme.colorScheme;
  return SliderTheme.of(context).copyWith(
    trackHeight: 16.0,
    trackGap: 6.0,
    padding: EdgeInsets.zero,
    overlayShape: const RoundSliderOverlayShape(overlayRadius: 6.0),
    thumbShape: const HandleThumbShape(),
    trackShape: const GappedSliderTrackShape(),
    tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 2.0),
    rangeThumbShape: const HandleRangeSliderThumbShape(),
    rangeTrackShape: const GappedRangeSliderTrackShape(),
    rangeTickMarkShape:
        const RoundRangeSliderTickMarkShape(tickMarkRadius: 2.0),
    thumbSize: WidgetStateProperty.resolveWith((states) {
      final pressed = states.contains(WidgetState.pressed) ||
          states.contains(WidgetState.focused);
      return Size(pressed ? 2.0 : 4.0, 44.0);
    }),
    activeTrackColor: cs.primary,
    inactiveTrackColor: cs.secondaryContainer,
    activeTickMarkColor: cs.onPrimary.withValues(alpha: 0.7),
    inactiveTickMarkColor: cs.onSecondaryContainer.withValues(alpha: 0.55),
    thumbColor: cs.primary,
    disabledActiveTrackColor: cs.onSurface.withValues(alpha: 0.38),
    disabledInactiveTrackColor: cs.onSurface.withValues(alpha: 0.12),
    disabledThumbColor: cs.onSurface.withValues(alpha: 0.38),
    valueIndicatorColor: cs.inverseSurface,
    valueIndicatorTextStyle:
        theme.textTheme.labelMedium?.copyWith(color: cs.onInverseSurface),
  );
}

class M3eSlider extends StatelessWidget {
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String? label;
  final ValueChanged<double>? onChanged;

  const M3eSlider({
    super.key,
    required this.value,
    this.min = 0.0,
    this.max = 1.0,
    this.divisions,
    this.label,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SliderTheme(
      data: _expressiveSliderTheme(context),
      child: Slider(
        padding: EdgeInsets.zero,
        value: value.clamp(min, max),
        min: min,
        max: max,
        divisions: divisions,
        label: label,
        onChanged: onChanged,
      ),
    );
  }
}

class M3eRangeSlider extends StatelessWidget {
  final RangeValues values;
  final double min;
  final double max;
  final int? divisions;
  final RangeLabels? labels;
  final ValueChanged<RangeValues>? onChanged;

  const M3eRangeSlider({
    super.key,
    required this.values,
    this.min = 0.0,
    this.max = 1.0,
    this.divisions,
    this.labels,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final start = values.start.clamp(min, max);
    final end = values.end.clamp(start, max);
    return SliderTheme(
      data: _expressiveSliderTheme(context),
      child: RangeSlider(
        padding: EdgeInsets.zero,
        values: RangeValues(start, end),
        min: min,
        max: max,
        divisions: divisions,
        labels: labels,
        onChanged: onChanged,
      ),
    );
  }
}
