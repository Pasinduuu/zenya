import 'package:flutter/material.dart';

import '../../core/theme/zenya_theme.dart';

class ZenyaPage extends StatelessWidget {
  const ZenyaPage({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: ZenyaColors.backgroundGradient),
      child: Padding(padding: padding, child: child),
    );
  }
}

class ZenyaCard extends StatelessWidget {
  const ZenyaCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin = EdgeInsets.zero,
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      width: double.infinity,
      margin: margin,
      padding: padding,
      decoration: ZenyaBox.card,
      child: child,
    );

    if (onTap == null) return card;

    return GestureDetector(onTap: onTap, child: card);
  }
}

class ZenyaHeader extends StatelessWidget {
  const ZenyaHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ZenyaText.pageTitle),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(subtitle!, style: ZenyaText.muted),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class ZenyaIconButton extends StatelessWidget {
  const ZenyaIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          gradient: primary ? ZenyaColors.primaryGradient : null,
          color: primary ? null : ZenyaColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: primary ? Colors.transparent : ZenyaColors.border,
          ),
          boxShadow: primary ? ZenyaShadows.glow : ZenyaShadows.soft,
        ),
        child: Icon(
          icon,
          color: primary ? Colors.white : ZenyaColors.text,
          size: 22,
        ),
      ),
    );
  }
}

class ZenyaGradientButton extends StatelessWidget {
  const ZenyaGradientButton({
    super.key,
    required this.label,
    required this.onTap,
    this.loading = false,
    this.icon,
  });

  final String label;
  final VoidCallback? onTap;
  final bool loading;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: Container(
        height: 54,
        alignment: Alignment.center,
        decoration: ZenyaBox.primaryPill,
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: Colors.white, size: 19),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class ZenyaAvatar extends StatelessWidget {
  const ZenyaAvatar({
    super.key,
    required this.name,
    this.photoUrl = '',
    this.size = 54,
  });

  final String name;
  final String photoUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? 'Z' : name.trim()[0].toUpperCase();

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: photoUrl.isEmpty ? ZenyaColors.primaryGradient : null,
        boxShadow: ZenyaShadows.soft,
      ),
      clipBehavior: Clip.antiAlias,
      child: photoUrl.isEmpty
          ? Center(
              child: Text(
                initial,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: size * 0.38,
                  fontWeight: FontWeight.w900,
                ),
              ),
            )
          : Image.network(
              photoUrl,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) {
                return Center(
                  child: Text(
                    initial,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: size * 0.38,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class ZenyaChip extends StatelessWidget {
  const ZenyaChip({super.key, required this.label, this.active = false});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: active
            ? ZenyaColors.primary.withValues(alpha: 0.12)
            : ZenyaColors.surfaceElevated,
        borderRadius: BorderRadius.circular(ZenyaRadius.pill),
        border: Border.all(
          color: active ? ZenyaColors.primary : ZenyaColors.border,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: active ? ZenyaColors.primary : ZenyaColors.textSecondary,
          fontSize: 13,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class ZenyaEmptyState extends StatelessWidget {
  const ZenyaEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.buttonText,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? buttonText;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ZenyaCard(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                color: ZenyaColors.primary.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: ZenyaColors.primary, size: 42),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: ZenyaText.sectionTitle,
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: ZenyaText.muted),
            if (buttonText != null && onTap != null) ...[
              const SizedBox(height: 22),
              ZenyaGradientButton(label: buttonText!, onTap: onTap),
            ],
          ],
        ),
      ),
    );
  }
}
