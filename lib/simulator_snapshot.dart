import 'dart:convert';

class SimulatorSnapshot {
  const SimulatorSnapshot({
    required this.terminal,
    required this.statistics,
    required this.integerRegisters,
    required this.floatingRegisters,
    required this.data,
    required this.cycles,
  });

  final String terminal;
  final SimulatorStatistics statistics;
  final List<String> integerRegisters;
  final List<String> floatingRegisters;
  final List<SimulatorMemoryWord> data;
  final List<SimulatorInstructionCycles> cycles;

  factory SimulatorSnapshot.decode(String payload) {
    final decoded = jsonDecode(payload);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid WinMIPS64 state snapshot.');
    }

    final registers = _map(decoded['registers']);
    final integerRegisters = _stringList(registers['integer']);
    final floatingRegisters = _stringList(registers['floating']);
    if (integerRegisters.length != 32 || floatingRegisters.length != 32) {
      throw const FormatException('Invalid WinMIPS64 register state.');
    }

    return SimulatorSnapshot(
      terminal: _string(decoded['terminal']),
      statistics: SimulatorStatistics.fromJson(_map(decoded['statistics'])),
      integerRegisters: integerRegisters,
      floatingRegisters: floatingRegisters,
      data: _list(decoded['data'])
          .map((value) => SimulatorMemoryWord.fromJson(_map(value)))
          .toList(growable: false),
      cycles: _list(decoded['cycles'])
          .map((value) => SimulatorInstructionCycles.fromJson(_map(value)))
          .toList(growable: false),
    );
  }
}

class SimulatorStatistics {
  const SimulatorStatistics({
    required this.cycles,
    required this.instructions,
    required this.cpi,
    required this.loads,
    required this.stores,
    required this.rawStalls,
    required this.wawStalls,
    required this.warStalls,
    required this.structuralStalls,
    required this.branchTakenStalls,
    required this.branchMispredictionStalls,
    required this.codeSize,
  });

  final int cycles;
  final int instructions;
  final String? cpi;
  final int loads;
  final int stores;
  final int rawStalls;
  final int wawStalls;
  final int warStalls;
  final int structuralStalls;
  final int branchTakenStalls;
  final int branchMispredictionStalls;
  final int codeSize;

  factory SimulatorStatistics.fromJson(Map<String, dynamic> json) {
    return SimulatorStatistics(
      cycles: _integer(json['cycles']),
      instructions: _integer(json['instructions']),
      cpi: json['cpi'] == null ? null : _string(json['cpi']),
      loads: _integer(json['loads']),
      stores: _integer(json['stores']),
      rawStalls: _integer(json['rawStalls']),
      wawStalls: _integer(json['wawStalls']),
      warStalls: _integer(json['warStalls']),
      structuralStalls: _integer(json['structuralStalls']),
      branchTakenStalls: _integer(json['branchTakenStalls']),
      branchMispredictionStalls: _integer(json['branchMispredictionStalls']),
      codeSize: _integer(json['codeSize']),
    );
  }
}

class SimulatorMemoryWord {
  const SimulatorMemoryWord({
    required this.address,
    required this.value,
    required this.label,
  });

  final int address;
  final String value;
  final String label;

  factory SimulatorMemoryWord.fromJson(Map<String, dynamic> json) {
    return SimulatorMemoryWord(
      address: _integer(json['address']),
      value: _string(json['value']),
      label: _string(json['label']),
    );
  }
}

class SimulatorInstructionCycles {
  const SimulatorInstructionCycles({
    required this.address,
    required this.instruction,
    required this.startCycle,
    required this.stageStartCycle,
    required this.stages,
  });

  final int address;
  final String instruction;
  final int startCycle;
  final int stageStartCycle;
  final List<SimulatorCycleStage> stages;

  factory SimulatorInstructionCycles.fromJson(Map<String, dynamic> json) {
    final encodedStages = _list(json['stages']);
    if (encodedStages.length > 24) {
      throw const FormatException('WinMIPS64 cycle window is too large.');
    }

    return SimulatorInstructionCycles(
      address: _integer(json['address']),
      instruction: _string(json['instruction']),
      startCycle: _integer(json['startCycle']),
      stageStartCycle: _integer(json['stageStartCycle']),
      stages: encodedStages
          .map((value) {
            final stage = _list(value);
            if (stage.length != 3) {
              throw const FormatException('Invalid WinMIPS64 cycle stage.');
            }
            return SimulatorCycleStage(
              stage: _integer(stage[0]),
              substage: _integer(stage[1]),
              cause: _integer(stage[2]),
            );
          })
          .toList(growable: false),
    );
  }
}

class SimulatorCycleStage {
  const SimulatorCycleStage({
    required this.stage,
    required this.substage,
    required this.cause,
  });

  final int stage;
  final int substage;
  final int cause;
}

Map<String, dynamic> _map(Object? value) {
  if (value is Map<String, dynamic>) return value;
  throw const FormatException('Invalid WinMIPS64 state object.');
}

List<dynamic> _list(Object? value) {
  if (value is List<dynamic>) return value;
  throw const FormatException('Invalid WinMIPS64 state list.');
}

List<String> _stringList(Object? value) {
  return _list(value).map(_string).toList(growable: false);
}

String _string(Object? value) {
  if (value is String) return value;
  throw const FormatException('Invalid WinMIPS64 state text.');
}

int _integer(Object? value) {
  if (value is int) return value;
  throw const FormatException('Invalid WinMIPS64 state number.');
}
