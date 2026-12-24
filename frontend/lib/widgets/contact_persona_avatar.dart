import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/contact.dart';
import '../services/owa_persona_photo_cache.dart';
import '../theme/ddt_theme.dart';

/// GAL / OWA photo, or initials when the mailbox has no picture.
///
/// Does not query the local DDT directory: contacts can be GAL-only.
class ContactPersonaAvatar extends StatefulWidget {
  const ContactPersonaAvatar({
    super.key,
    required this.contact,
    required this.size,
    this.borderRadius,
  });

  final Contact contact;
  final double size;
  final BorderRadius? borderRadius;

  @override
  State<ContactPersonaAvatar> createState() => _ContactPersonaAvatarState();
}

class _ContactPersonaAvatarState extends State<ContactPersonaAvatar> {
  Uint8List? _bytes;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ContactPersonaAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.contact.id != widget.contact.id ||
        oldWidget.contact.primaryEmail != widget.contact.primaryEmail) {
      _bytes = null;
      _load();
    }
  }

  Future<void> _load() async {
    if (widget.contact.id.isEmpty &&
        (widget.contact.primaryEmail ?? '').isEmpty) {
      return;
    }
    final request = ++_request;
    final bytes = await OwaPersonaPhotoCache.instance.load(
      personId: widget.contact.id,
      email: widget.contact.primaryEmail,
      adObjectId: widget.contact.adObjectId,
      size: widget.size >= 72 ? 'HR240x240' : 'HR96x96',
    );
    if (!mounted || request != _request) return;
    setState(() => _bytes = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final radius =
        widget.borderRadius ?? BorderRadius.circular(widget.size / 2);
    final bytes = _bytes;
    if (bytes == null) {
      return _InitialsAvatar(
        size: widget.size,
        radius: radius,
        name: widget.contact.displayName,
      );
    }

    final pixels = (widget.size * MediaQuery.devicePixelRatioOf(context))
        .round()
        .clamp(32, 256);
    return ClipRRect(
      borderRadius: radius,
      child: Image.memory(
        bytes,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.cover,
        cacheWidth: pixels,
        cacheHeight: pixels,
        gaplessPlayback: true,
        filterQuality: FilterQuality.low,
        errorBuilder: (_, _, _) {
          return _InitialsAvatar(
            size: widget.size,
            radius: radius,
            name: widget.contact.displayName,
          );
        },
      ),
    );
  }
}

class _InitialsAvatar extends StatelessWidget {
  const _InitialsAvatar({
    required this.size,
    required this.radius,
    required this.name,
  });

  final double size;
  final BorderRadius radius;
  final String name;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: DdtTheme.primaryColor.withValues(alpha: isDark ? 0.22 : 0.12),
        borderRadius: radius,
        border: Border.all(
          color: DdtTheme.borderSubtle(context),
          width: DdtTheme.borderWidth,
        ),
      ),
      child: Text(
        _initials(name),
        style: DdtTheme.style(
          fontSize: (size * 0.34).clamp(10.0, 22.0),
          fontWeight: FontWeight.w600,
          color: isDark ? DdtTheme.accentColor : DdtTheme.primaryColor,
        ),
      ),
    );
  }

  String _initials(String value) {
    final parts = value
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts[0].substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
  }
}
