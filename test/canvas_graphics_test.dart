import 'package:flutter_test/flutter_test.dart';
import 'package:m64_engine/canvas_graphics.dart';
import 'package:m64_engine/simulator_snapshot.dart';

void main() {
  test('decodes triangles from 64-bit command slots until the terminator', () {
    final memory = [
      _word(0x200, '0000000000000001'),
      _word(0x208, '00000000FFFF0000'),
      _word(0x210, 'FFFFFFFFFFFFFFFF'),
      _word(0x218, '0000000000000020'),
      _word(0x220, '0000000000000030'),
      _word(0x228, '0000000000000020'),
      _word(0x230, '0000000000000020'),
      _word(0x238, '0000000000000040'),
      _word(0x240, '0000000000000000'),
    ];

    final triangles = decodeCanvasTriangles(memory);

    expect(triangles, hasLength(1));
    expect(triangles.single.color, 0xFFFF0000);
    expect(
      [
        triangles.single.x1,
        triangles.single.y1,
        triangles.single.x2,
        triangles.single.y2,
        triangles.single.x3,
        triangles.single.y3,
      ],
      [-1, 32, 48, 32, 32, 64],
    );
  });

  test('reports unsupported opcodes rather than silently ignoring them', () {
    expect(
      () => decodeCanvasTriangles([_word(0x200, '0000000000000002')]),
      throwsFormatException,
    );
  });

  test('decodes and applies translation, rotation, and scale commands', () {
    const fields = [
      '0000000000000002',
      '00000000FF00FF00',
      '0000000000000064',
      '0000000000000032',
      '000000000000005A',
      '00000000000007D0',
      '00000000000003E8',
      '000000000000000A',
      '0000000000000000',
      '0000000000000000',
      '000000000000000A',
      '000000000000000A',
      '000000000000000A',
    ];
    final memory = [
      for (var index = 0; index < fields.length; index++)
        _word(0x200 + index * 8, fields[index]),
      _word(0x268, '0000000000000000'),
    ];

    final triangle = decodeCanvasTriangles(memory).single;
    final point = triangle.transformPoint(10, 0);

    expect(triangle.color, 0xFF00FF00);
    expect(point.x, closeTo(100, 0.0001));
    expect(point.y, closeTo(70, 0.0001));
  });

  test('decodes text and triangles in command-buffer order', () {
    const textFields = [3, 0xFFFFFFFF, 12, 24, 18, 0x100];
    const triangleFields = [1, 0xFFFF0000, 0, 0, 10, 0, 0, 10];
    final fields = [...textFields, ...triangleFields, 0];
    final memory = [
      for (var index = 0; index < fields.length; index++)
        _word(
          0x200 + index * 8,
          fields[index].toRadixString(16).padLeft(16, '0'),
        ),
      _word(0x100, '000080989FF06948'),
    ];

    final commands = decodeCanvasCommands(memory);

    expect(commands, hasLength(2));
    expect(commands.first, isA<CanvasText>());
    final text = commands.first as CanvasText;
    expect(text.text, 'Hi😀');
    expect(text.color, 0xFFFFFFFF);
    expect([text.x, text.y, text.fontSize], [12, 24, 18]);
    expect(commands.last, isA<CanvasTriangle>());
    expect(decodeCanvasTriangles(memory), hasLength(1));
  });

  test('rejects incomplete text commands and invalid UTF-8 strings', () {
    expect(
      () => decodeCanvasCommands([
        _word(0x200, '0000000000000003'),
        _word(0x208, '00000000FFFFFFFF'),
        _word(0x210, '0000000000000000'),
        _word(0x218, '0000000000000000'),
        _word(0x220, '0000000000000010'),
      ]),
      throwsFormatException,
    );
    expect(
      () => decodeCanvasCommands([
        _word(0x200, '0000000000000003'),
        _word(0x208, '00000000FFFFFFFF'),
        _word(0x210, '0000000000000000'),
        _word(0x218, '0000000000000000'),
        _word(0x220, '0000000000000010'),
        _word(0x228, '0000000000000100'),
        _word(0x100, '00000000000000FF'),
      ]),
      throwsFormatException,
    );
  });
}

SimulatorMemoryWord _word(int address, String value) {
  return SimulatorMemoryWord(address: address, value: value, label: '');
}
