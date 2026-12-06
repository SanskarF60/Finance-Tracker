/// Phase of a write-ahead recovery journal for multi-file batch commits.
enum JournalPhase { prepared, committing }

/// Entry inside a [WriteAheadJournal] describing one file in a batch commit.
class JournalEntry {
  const JournalEntry({
    required this.relativePath,
    required this.stagedRelativePath,
    required this.hadOriginal,
  });

  final String relativePath;
  final String stagedRelativePath;
  final bool hadOriginal;

  Map<String, dynamic> toJson() => {
    'relativePath': relativePath,
    'stagedRelativePath': stagedRelativePath,
    'hadOriginal': hadOriginal,
  };

  factory JournalEntry.fromJson(Map<String, dynamic> json) {
    return JournalEntry(
      relativePath: json['relativePath'] as String,
      stagedRelativePath: json['stagedRelativePath'] as String,
      hadOriginal: json['hadOriginal'] as bool,
    );
  }
}

/// Write-ahead recovery journal persisted during multi-file batch mutations.
class WriteAheadJournal {
  const WriteAheadJournal({
    required this.batchId,
    required this.phase,
    required this.entries,
    required this.createdAt,
  });

  final String batchId;
  final JournalPhase phase;
  final List<JournalEntry> entries;
  final DateTime createdAt;

  WriteAheadJournal copyWith({JournalPhase? phase}) {
    return WriteAheadJournal(
      batchId: batchId,
      phase: phase ?? this.phase,
      entries: entries,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'batchId': batchId,
    'phase': phase.name,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'entries': entries.map((e) => e.toJson()).toList(),
  };

  factory WriteAheadJournal.fromJson(Map<String, dynamic> json) {
    final phaseName = json['phase'] as String;
    final phase = JournalPhase.values.firstWhere((p) => p.name == phaseName);
    final rawEntries = json['entries'] as List<dynamic>;
    return WriteAheadJournal(
      batchId: json['batchId'] as String,
      phase: phase,
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      entries: rawEntries
          .map((e) => JournalEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
