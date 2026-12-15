import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'demo_finance.dart';

// A conspicuous sample, never a fabricated bank receipt or identity document.
Future<String> createDemoSeedProof() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawColor(const ui.Color(0xffffffff), ui.BlendMode.src);
  final builder =
      ui.ParagraphBuilder(ui.ParagraphStyle(fontSize: 24, height: 1.5))
        ..pushStyle(ui.TextStyle(color: const ui.Color(0xffb42318)))
        ..addText(
          'DEMO - TEST DOCUMENT\n\nNOT A PAYMENT RECEIPT\nNOT A LEGAL / ID DOCUMENT\n\nLocal UI testing only.\nNo real payment has been made.',
        );
  final paragraph = builder.build()
    ..layout(const ui.ParagraphConstraints(width: 550));
  canvas.drawParagraph(paragraph, const ui.Offset(24, 20));
  final picture = recorder.endRecording();
  final image = await picture.toImage(600, 380);
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return encodeProof(bytes!.buffer.asUint8List());
  } finally {
    image.dispose();
    picture.dispose();
  }
}

// The full-size illustration stays available to the UI. Only the local fixture
// copy is resized to the same validated limit as other persisted fixture images.
Future<({String photo, String proof})> loadDemoSeedAssets() async {
  final data = await rootBundle.load(
    'assets/illustrations/venues/badminton.png',
  );
  return (
    photo: await createDemoSeedPhoto(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    ),
    proof: await createDemoSeedProof(),
  );
}

Future<String> createDemoSeedPhoto(Uint8List source) async {
  for (final width in [512, 384, 256, 128]) {
    final codec = await ui.instantiateImageCodec(source, targetWidth: width);
    try {
      final frame = await codec.getNextFrame();
      try {
        final png = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (png != null && png.lengthInBytes <= maxProofBytes) {
          return encodeProof(
            png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
          );
        }
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }
  throw const FormatException('Không thể chuẩn bị ảnh minh họa dưới 400 KB.');
}
