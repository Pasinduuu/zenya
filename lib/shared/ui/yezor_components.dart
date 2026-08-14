import 'package:flutter/material.dart';

import '../../core/theme/yezor_theme.dart';

class YezorPage extends StatelessWidget {
  const YezorPage({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: YezorColors.backgroundGradient),
      child: Padding(padding: padding, child: child),
    );
  }
}

class YezorCard extends StatelessWidget {
  const YezorCard({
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
      decoration: YezorBox.card,
      child: child,
    );

    if (onTap == null) return card;

    return GestureDetector(onTap: onTap, child: card);
  }
}

class YezorHeader extends StatelessWidget {
  const YezorHeader({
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
                Text(title, style: YezorText.pageTitle),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(subtitle!, style: YezorText.muted),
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

class YezorIconButton extends StatelessWidget {
  const YezorIconButton({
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
          gradient: primary ? YezorColors.primaryGradient : null,
          color: primary ? null : YezorColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: primary ? Colors.transparent : YezorColors.border,
          ),
          boxShadow: primary ? YezorShadows.glow : YezorShadows.soft,
        ),
        child: Icon(
          icon,
          color: primary ? Colors.white : YezorColors.text,
          size: 22,
        ),
      ),
    );
  }
}

class YezorGradientButton extends StatelessWidget {
  const YezorGradientButton({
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
        decoration: YezorBox.primaryPill,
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

class YezorAvatar extends StatelessWidget {
  const YezorAvatar({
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
        gradient: photoUrl.isEmpty ? YezorColors.primaryGradient : null,
        boxShadow: YezorShadows.soft,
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

class YezorChip extends StatelessWidget {
  const YezorChip({super.key, required this.label, this.active = false});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: active
            ? YezorColors.primary.withValues(alpha: 0.12)
            : YezorColors.surfaceElevated,
        borderRadius: BorderRadius.circular(YezorRadius.pill),
        border: Border.all(
          color: active ? YezorColors.primary : YezorColors.border,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: active ? YezorColors.primary : YezorColors.textSecondary,
          fontSize: 13,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class YezorEmptyState extends StatelessWidget {
  const YezorEmptyState({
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
      child: YezorCard(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                color: YezorColors.primary.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: YezorColors.primary, size: 42),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: YezorText.sectionTitle,
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: YezorText.muted),
            if (buttonText != null && onTap != null) ...[
              const SizedBox(height: 22),
              YezorGradientButton(label: buttonText!, onTap: onTap),
            ],
          ],
        ),
      ),
    );
  }
}
