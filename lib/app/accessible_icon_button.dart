import 'package:flutter/material.dart';

/// macOS exposes the action name even when the pointer is not over its tooltip.
class AccessibleIconButton extends StatelessWidget {
  const AccessibleIconButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
    required this.icon,
    this.filled = false,
  });
  final String tooltip;
  final VoidCallback? onPressed;
  final Widget icon;
  final bool filled;

  @override
  Widget build(BuildContext context) => Semantics(
    label: tooltip,
    button: true,
    enabled: onPressed != null,
    onTap: onPressed,
    child: ExcludeSemantics(
      child: filled
          ? IconButton.filled(
              style: IconButton.styleFrom(
                shape: const CircleBorder(),
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
              ),
              tooltip: tooltip,
              onPressed: onPressed,
              icon: icon,
            )
          : IconButton(tooltip: tooltip, onPressed: onPressed, icon: icon),
    ),
  );
}
