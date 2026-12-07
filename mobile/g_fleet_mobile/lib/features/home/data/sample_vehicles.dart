/// Frontend examples only. These are not fleet records or business prices.
class SampleVehicle {
  const SampleVehicle({
    required this.make,
    required this.model,
    required this.category,
    required this.dailyRatePesos,
    this.referenceId,
    this.isLocal = true,
  });

  final String make;
  final String model;
  final String category;
  final int dailyRatePesos;
  final String? referenceId;
  final bool isLocal;

  String get name => '$make $model';
}

// Temporary categories pending an approved fleet taxonomy.
const sampleVehicleCategories = ['Sedan', 'SUV', 'MPV'];

const sampleVehicles = [
  SampleVehicle(
    make: 'Toyota',
    model: 'Vios',
    category: 'Sedan',
    dailyRatePesos: 1800,
    referenceId: 'SGT-Sedan-00001',
  ),
  SampleVehicle(
    make: 'Honda',
    model: 'City',
    category: 'Sedan',
    dailyRatePesos: 2000,
    referenceId: 'SGT-Sedan-00002',
  ),
  SampleVehicle(
    make: 'Toyota',
    model: 'Innova',
    category: 'MPV',
    dailyRatePesos: 3000,
    referenceId: 'SGT-MPV-00001',
  ),
  SampleVehicle(
    make: 'Mitsubishi',
    model: 'Montero Sport',
    category: 'SUV',
    dailyRatePesos: 3500,
    referenceId: 'SGT-SUV-00001',
  ),
];
