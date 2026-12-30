import 'dart:math' as math;

import 'simulator_snapshot.dart';

const canvasCommandBufferAddress = 0x200;
const canvasWidth = 320.0;
const canvasHeight = 240.0;

class CanvasTriangle {
  const CanvasTriangle({
    required this.color,
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    required this.x3,
    required this.y3,
    this.translateX = 0,
    this.translateY = 0,
    this.rotationDegrees = 0,
    this.scaleXPermille = 1000,
    this.scaleYPermille = 1000,
  });

  final int color;
  final int x1;
  final int y1;
  final int x2;
  final int y2;
  final int x3;
  final int y3;
  final int translateX;
  final int translateY;
  final int rotationDegrees;
  final int scaleXPermille;
  final int scaleYPermille;

  CanvasPoint transformPoint(int x, int y) {
    final scaledX = x * scaleXPermille / 1000;
    final scaledY = y * scaleYPermille / 1000;
    final radians = rotationDegrees * math.pi / 180;
    final cosine = math.cos(radians);
    final sine = math.sin(radians);
    return CanvasPoint(
      translateX + scaledX * cosine - scaledY * sine,
      translateY + scaledX * sine + scaledY * cosine,
    );
  }
}

class CanvasPoint {
  const CanvasPoint(this.x, this.y);

  final double x;
  final double y;
}

List<CanvasTriangle> decodeCanvasTriangles(List<SimulatorMemoryWord> memory) {
  final wordsByAddress = {for (final word in memory) word.address: word.value};
  final triangles = <CanvasTriangle>[];
  const bytesPerWord = 8;
  for (
    var address = canvasCommandBufferAddress;
    wordsByAddress.containsKey(address);
  ) {
    final opcode = _readUnsignedWord(wordsByAddress[address]!, address);
    if (opcode == BigInt.zero) break;
    if (opcode != BigInt.one && opcode != BigInt.from(2)) {
      throw FormatException(
        'Unsupported canvas opcode $opcode at 0x${address.toRadixString(16)}.',
      );
    }

    final isTransformed = opcode == BigInt.from(2);
    final wordsPerCommand = isTransformed ? 13 : 8;
    final fields = List<int>.generate(wordsPerCommand, (index) {
      final fieldAddress = address + index * bytesPerWord;
      final value = wordsByAddress[fieldAddress];
      if (value == null) {
        throw FormatException(
          'Incomplete triangle command at 0x${address.toRadixString(16)}.',
        );
      }
      final word = _readUnsignedWord(value, fieldAddress);
      if (index == 1) {
        return (word & BigInt.from(0xFFFFFFFF)).toInt();
      }
      if (index == 0) return 0;
      final signedValue = word.isNegative || word < (BigInt.one << 63)
          ? word
          : word - (BigInt.one << 64);
      return signedValue.toInt();
    });

    triangles.add(
      isTransformed
          ? CanvasTriangle(
              color: fields[1],
              translateX: fields[2],
              translateY: fields[3],
              rotationDegrees: fields[4],
              scaleXPermille: fields[5],
              scaleYPermille: fields[6],
              x1: fields[7],
              y1: fields[8],
              x2: fields[9],
              y2: fields[10],
              x3: fields[11],
              y3: fields[12],
            )
          : CanvasTriangle(
              color: fields[1],
              x1: fields[2],
              y1: fields[3],
              x2: fields[4],
              y2: fields[5],
              x3: fields[6],
              y3: fields[7],
            ),
    );

    address += bytesPerWord * wordsPerCommand;
  }

  return List.unmodifiable(triangles);
}

BigInt _readUnsignedWord(String value, int address) {
  final trimmed = value.trim();
  if (!RegExp(r'^[0-9a-fA-F]{1,16}$').hasMatch(trimmed)) {
    throw FormatException(
      'Invalid canvas word at 0x${address.toRadixString(16)}.',
    );
  }
  return BigInt.parse(trimmed, radix: 16);
}
