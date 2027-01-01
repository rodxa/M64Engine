import 'dart:convert';
import 'dart:math' as math;

import 'simulator_snapshot.dart';

const canvasCommandBufferAddress = 0x200;
const canvasWidth = 320.0;
const canvasHeight = 240.0;

sealed class CanvasCommand {
  const CanvasCommand();
}

class CanvasTriangle extends CanvasCommand {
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

class CanvasText extends CanvasCommand {
  const CanvasText({
    required this.color,
    required this.x,
    required this.y,
    required this.fontSize,
    required this.text,
  });

  final int color;
  final int x;
  final int y;
  final int fontSize;
  final String text;
}

class CanvasPoint {
  const CanvasPoint(this.x, this.y);

  final double x;
  final double y;
}

List<CanvasCommand> decodeCanvasCommands(List<SimulatorMemoryWord> memory) {
  final wordsByAddress = {for (final word in memory) word.address: word.value};
  final commands = <CanvasCommand>[];
  const bytesPerWord = 8;
  for (
    var address = canvasCommandBufferAddress;
    wordsByAddress.containsKey(address);
  ) {
    final opcode = _readUnsignedWord(wordsByAddress[address]!, address);
    if (opcode == BigInt.zero) break;
    if (opcode != BigInt.one &&
        opcode != BigInt.from(2) &&
        opcode != BigInt.from(3)) {
      throw FormatException(
        'Unsupported canvas opcode $opcode at 0x${address.toRadixString(16)}.',
      );
    }

    if (opcode == BigInt.from(3)) {
      final color =
          (_readFieldWord(wordsByAddress, address, 1) & BigInt.from(0xFFFFFFFF))
              .toInt();
      final x = _readField(wordsByAddress, address, 2);
      final y = _readField(wordsByAddress, address, 3);
      final fontSize = _readField(wordsByAddress, address, 4);
      final textAddress = _readField(wordsByAddress, address, 5);
      if (fontSize < 1 || fontSize > 128) {
        throw FormatException(
          'Invalid canvas text size $fontSize at 0x${address.toRadixString(16)}.',
        );
      }
      if (textAddress < 0) {
        throw FormatException(
          'Invalid canvas text address $textAddress at '
          '0x${address.toRadixString(16)}.',
        );
      }
      commands.add(
        CanvasText(
          color: color,
          x: x,
          y: y,
          fontSize: fontSize,
          text: _readNullTerminatedUtf8(wordsByAddress, textAddress),
        ),
      );
      address += bytesPerWord * 6;
      continue;
    }

    final isTransformed = opcode == BigInt.from(2);
    final wordsPerCommand = isTransformed ? 13 : 8;
    final fields = List<int>.generate(wordsPerCommand, (index) {
      if (index == 0) return 0;
      if (index == 1) {
        return (_readFieldWord(wordsByAddress, address, index) &
                BigInt.from(0xFFFFFFFF))
            .toInt();
      }
      return _readField(wordsByAddress, address, index);
    });

    commands.add(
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

  return List.unmodifiable(commands);
}

List<CanvasTriangle> decodeCanvasTriangles(List<SimulatorMemoryWord> memory) {
  return List.unmodifiable(
    decodeCanvasCommands(memory).whereType<CanvasTriangle>(),
  );
}

int _readField(Map<int, String> wordsByAddress, int commandAddress, int index) {
  final word = _readFieldWord(wordsByAddress, commandAddress, index);
  final signedValue = word < (BigInt.one << 63)
      ? word
      : word - (BigInt.one << 64);
  return signedValue.toInt();
}

BigInt _readFieldWord(
  Map<int, String> wordsByAddress,
  int commandAddress,
  int index,
) {
  const bytesPerWord = 8;
  final fieldAddress = commandAddress + index * bytesPerWord;
  final value = wordsByAddress[fieldAddress];
  if (value == null) {
    throw FormatException(
      'Incomplete canvas command at 0x${commandAddress.toRadixString(16)}.',
    );
  }
  return _readUnsignedWord(value, fieldAddress);
}

String _readNullTerminatedUtf8(
  Map<int, String> wordsByAddress,
  int stringAddress,
) {
  const bytesPerWord = 8;
  final maxAddress = wordsByAddress.keys.reduce(math.max);
  if (stringAddress >= maxAddress + bytesPerWord) {
    throw FormatException(
      'Canvas text address 0x${stringAddress.toRadixString(16)} is outside data memory.',
    );
  }

  final bytes = <int>[];
  for (
    var address = stringAddress;
    address < maxAddress + bytesPerWord;
    address++
  ) {
    final wordAddress = address - address % bytesPerWord;
    final value = wordsByAddress[wordAddress];
    if (value == null) {
      throw FormatException(
        'Incomplete string at 0x${stringAddress.toRadixString(16)}.',
      );
    }
    final word = _readUnsignedWord(value, wordAddress);
    final byte = ((word >> ((address % bytesPerWord) * 8)) & BigInt.from(0xFF))
        .toInt();
    if (byte == 0) {
      try {
        return utf8.decode(bytes);
      } on FormatException {
        throw FormatException(
          'Invalid UTF-8 string at 0x${stringAddress.toRadixString(16)}.',
        );
      }
    }
    bytes.add(byte);
  }
  throw FormatException(
    'Unterminated string at 0x${stringAddress.toRadixString(16)}.',
  );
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
