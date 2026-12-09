/// Suivi du poids, de l'eau et de la marche (cf. §3.5 et §3.6).
library;

/// Une pesée. Les pesées sont datées ; une seule par jour est conservée.
class WeightEntry {
  const WeightEntry({required this.date, required this.weightKg});

  final DateTime date;
  final double weightKg;

  Map<String, dynamic> toJson() => {
    'date': DateTime(date.year, date.month, date.day).toIso8601String(),
    'weightKg': weightKg,
  };

  factory WeightEntry.fromJson(Map<String, dynamic> json) => WeightEntry(
    date: DateTime.parse(json['date'] as String),
    weightKg: (json['weightKg'] as num).toDouble(),
  );
}

/// Nombre de verres d'eau bus dans la journée (F5.5).
class WaterEntry {
  const WaterEntry({required this.date, required this.glasses});

  final DateTime date;
  final int glasses;

  Map<String, dynamic> toJson() => {
    'date': DateTime(date.year, date.month, date.day).toIso8601String(),
    'glasses': glasses,
  };

  factory WaterEntry.fromJson(Map<String, dynamic> json) => WaterEntry(
    date: DateTime.parse(json['date'] as String),
    glasses: (json['glasses'] as num).toInt(),
  );
}

/// Marche enregistrée (capteur de pas ou saisie), F6.3.
class WalkEntry {
  const WalkEntry({
    required this.date,
    required this.steps,
    required this.minutes,
    required this.kcalBurned,
    this.isCompensation = false,
  });

  final DateTime date;
  final int steps;
  final int minutes;
  final double kcalBurned;

  /// Vrai si cette marche répond à un excès de calories du jour.
  final bool isCompensation;

  Map<String, dynamic> toJson() => {
    'date': DateTime(date.year, date.month, date.day).toIso8601String(),
    'steps': steps,
    'minutes': minutes,
    'kcalBurned': kcalBurned,
    'isCompensation': isCompensation,
  };

  factory WalkEntry.fromJson(Map<String, dynamic> json) => WalkEntry(
    date: DateTime.parse(json['date'] as String),
    steps: (json['steps'] as num).toInt(),
    minutes: (json['minutes'] as num).toInt(),
    kcalBurned: (json['kcalBurned'] as num).toDouble(),
    isCompensation: json['isCompensation'] as bool? ?? false,
  );
}
