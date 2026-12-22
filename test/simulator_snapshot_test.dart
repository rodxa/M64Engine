import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:m64_engine/simulator_snapshot.dart';

void main() {
  test('decodes simulator state for the inspection tabs', () {
    final snapshot = SimulatorSnapshot.decode(
      jsonEncode({
        'terminal': 'output',
        'statistics': {
          'cycles': 5,
          'instructions': 2,
          'cpi': '2.500',
          'loads': 1,
          'stores': 0,
          'rawStalls': 1,
          'wawStalls': 0,
          'warStalls': 0,
          'structuralStalls': 0,
          'branchTakenStalls': 0,
          'branchMispredictionStalls': 0,
          'codeSize': 8,
        },
        'registers': {
          'integer': List.filled(32, '0000000000000000'),
          'floating': List.filled(32, '0.00000000'),
        },
        'data': [
          {'address': 0, 'value': '0000000000000000', 'label': '.word 0'},
        ],
        'cycles': [
          {
            'address': 4,
            'instruction': 'dadd r1,r2,r3',
            'startCycle': 0,
            'stageStartCycle': 0,
            'stages': [
              [1, 0, 0],
              [2, 0, 0],
            ],
          },
        ],
      }),
    );

    expect(snapshot.terminal, 'output');
    expect(snapshot.statistics.cpi, '2.500');
    expect(snapshot.integerRegisters, hasLength(32));
    expect(snapshot.integerRegisters.first, '0000000000000000');
    expect(snapshot.floatingRegisters, hasLength(32));
    expect(snapshot.floatingRegisters.first, '0.00000000');
    expect(snapshot.data.single.address, 0);
    expect(snapshot.data.single.label, '.word 0');
    expect(snapshot.cycles.single.address, 4);
    expect(snapshot.cycles.single.instruction, 'dadd r1,r2,r3');
    expect(snapshot.cycles.single.stageStartCycle, 0);
    expect(snapshot.cycles.single.stages.last.stage, 2);
  });

  test('rejects cycle history larger than the rendered window', () {
    expect(
      () => SimulatorInstructionCycles.fromJson({
        'address': 0,
        'instruction': 'nop',
        'startCycle': 0,
        'stageStartCycle': 0,
        'stages': List.filled(25, [0, 0, 0]),
      }),
      throwsFormatException,
    );
  });
}
