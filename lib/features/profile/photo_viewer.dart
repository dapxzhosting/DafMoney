import 'dart:typed_data';

import 'package:flutter/material.dart';

Future<void> showProfilePhotoViewer(
  BuildContext context, {
  required Uint8List photo,
  required String heroTag,
  required VoidCallback onChange,
}) {
  return Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => _Viewer(
        photo: photo,
        heroTag: heroTag,
        onChange: onChange,
      ),
      transitionsBuilder: (_, animation, __, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

class _Viewer extends StatelessWidget {
  const _Viewer({
    required this.photo,
    required this.heroTag,
    required this.onChange,
  });

  final Uint8List photo;
  final String heroTag;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Foto profil'),
      ),
      body: GestureDetector(
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0).abs() > 700) Navigator.pop(context);
        },
        child: Center(
          child: InteractiveViewer(
            minScale: 1,
            maxScale: 6,
            child: Hero(
              tag: heroTag,
              child: Image.memory(photo, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: FilledButton.icon(
            onPressed: () {
              Navigator.pop(context);
              onChange();
            },
            icon: const Icon(Icons.photo_camera_rounded),
            label: const Text('Ganti foto'),
          ),
        ),
      ),
    );
  }
}
