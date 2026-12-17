import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

typedef Json = Map<String, dynamic>;

enum ResourceKind {
  profile('profile', 'Profil'),
  goal('nutrition_goal', 'Cel żywieniowy'),
  plan('plan_entry', 'Wpis planu'),
  diary('diary_entry', 'Wpis dziennika');

  const ResourceKind(this.wireName, this.label);
  final String wireName;
  final String label;

  static ResourceKind fromWire(String value) =>
      values.firstWhere((kind) => kind.wireName == value);
}

enum MutationKind { create, update, delete }

enum Nutrient {
  kcal('kcal', 'Energia', 'kcal'),
  protein('protein_g', 'Białko', 'g'),
  carbohydrates('carbohydrate_g', 'Węglowodany', 'g'),
  fat('fat_g', 'Tłuszcz', 'g');

  const Nutrient(this.key, this.label, this.unit);
  final String key;
  final String label;
  final String unit;
}

class Nutrition {
  const Nutrition([this.values = const {}]);

  final Map<Nutrient, num?> values;

  factory Nutrition.fromJson(Object? value) {
    final data = value is Map ? value : const {};
    return Nutrition({
      for (final field in Nutrient.values) field: data[field.key] as num?,
    });
  }

  num? operator [](Nutrient field) => values[field];

  Nutrition times(num multiplier) => Nutrition({
    for (final field in Nutrient.values)
      field: this[field] == null ? null : this[field]! * multiplier,
  });

  Json snapshot() {
    final missing = Nutrient.values
        .where((field) => this[field] == null)
        .map((field) => field.key)
        .toList();
    return {
      for (final field in Nutrient.values) field.key: this[field],
      'completeness': missing.isEmpty ? 'complete' : 'partial',
      'missing': missing,
    };
  }
}

class NutritionTotal {
  const NutritionTotal(this.value, this.missingCount);
  final num? value;
  final int missingCount;

  static NutritionTotal forDay(Iterable<Nutrition> values, Nutrient field) {
    num total = 0;
    var known = 0;
    var missing = 0;
    for (final nutrition in values) {
      final value = nutrition[field];
      if (value == null) {
        missing++;
      } else {
        total += value;
        known++;
      }
    }
    return NutritionTotal(known == 0 && missing > 0 ? null : total, missing);
  }
}

class AccountIdentity {
  const AccountIdentity({
    required this.id,
    required this.email,
    required this.timeZone,
  });
  final String id;
  final String email;
  final String timeZone;

  factory AccountIdentity.fromJson(Json json) => AccountIdentity(
    id: json['id'] as String,
    email: json['email'] as String,
    timeZone: json['time_zone'] as String? ?? 'UTC',
  );

  Json toJson() => {'id': id, 'email': email, 'time_zone': timeZone};

  static final _locations = (() {
    zones.initializeTimeZones();
    return tz.timeZoneDatabase.locations;
  })();

  String dayAt(DateTime instant) {
    final location = _locations[timeZone] ?? tz.UTC;
    return localDay(tz.TZDateTime.from(instant, location));
  }
}

String localDay(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

String shiftDay(String day, int offset) =>
    localDay(DateTime.parse('${day}T00:00:00Z').add(Duration(days: offset)));

class ProfileData {
  const ProfileData(
    this.id,
    this.version,
    this.target,
    this.allergens,
    this.excludedProducts,
  );
  final String id;
  final int version;
  final int target;
  final List<String> allergens;
  final List<String> excludedProducts;

  factory ProfileData.fromJson(Json json) => ProfileData(
    json['id'] as String,
    json['version'] as int,
    json['daily_kcal_target'] as int,
    (json['allergens'] as List? ?? const []).cast<String>(),
    (json['excluded_products'] as List? ?? const []).cast<String>(),
  );
}

class PlannedMeal {
  const PlannedMeal(
    this.id,
    this.version,
    this.day,
    this.recipeId,
    this.servings,
    this.perServing,
  );
  final String id;
  final int version;
  final String day;
  final String recipeId;
  final num servings;
  final Nutrition perServing;

  factory PlannedMeal.fromJson(Json json) {
    final snapshot = json['estimate_snapshot'];
    return PlannedMeal(
      json['id'] as String,
      json['version'] as int,
      json['date'] as String,
      json['recipe_version_id'] as String,
      json['servings'] as num,
      Nutrition.fromJson(
        snapshot is Map ? snapshot['estimate_per_serving'] ?? snapshot : null,
      ),
    );
  }

  Nutrition get nutrition => perServing.times(servings);
}

class DiaryMeal {
  const DiaryMeal(
    this.id,
    this.version,
    this.day,
    this.name,
    this.nutrition,
    this.recipeId,
    this.planEntryId,
    this.quantity,
    this.unit,
    this.origin,
  );
  final String id;
  final int version;
  final String day;
  final String? name;
  final Nutrition nutrition;
  final String? recipeId;
  final String? planEntryId;
  final num? quantity;
  final String? unit;
  final String? origin;

  factory DiaryMeal.fromJson(Json json) => DiaryMeal(
    json['id'] as String,
    json['version'] as int,
    json['date'] as String,
    json['name'] as String?,
    Nutrition.fromJson(json['nutrition_snapshot']),
    json['recipe_version_id'] as String?,
    json['plan_entry_id'] as String?,
    json['quantity'] as num?,
    json['unit'] as String?,
    json['origin'] as String?,
  );
}

class CachedRecord {
  const CachedRecord(this.kind, this.id, this.version, this.data);
  final ResourceKind kind;
  final String id;
  final int version;
  final Json? data;

  factory CachedRecord.fromChange(Json json) => CachedRecord(
    ResourceKind.fromWire(json['resource_type'] as String),
    json['resource_id'] as String,
    json['version'] as int,
    json['action'] == 'delete'
        ? null
        : Map<String, dynamic>.from(json['resource'] as Map),
  );
}

class PendingMutation {
  const PendingMutation({
    required this.id,
    required this.kind,
    required this.resourceId,
    required this.action,
    required this.body,
    required this.preview,
    this.baseVersion,
    this.planDependency,
    this.conflict,
  });
  final String id;
  final ResourceKind kind;
  final String resourceId;
  final MutationKind action;
  final Json body;
  final Json? preview;
  final int? baseVersion;
  final String? planDependency;
  final String? conflict;
  int get projectedVersion => (baseVersion ?? 0) + 1;
}

enum LocalConflictResolution { replay, copy, applyToProfile }

class AccountConflict {
  const AccountConflict({
    required this.pending,
    required this.latest,
    required this.remote,
    required this.keep,
    required this.dependentDiaryCount,
  });

  final PendingMutation pending;
  final PendingMutation latest;
  final CachedRecord? remote;
  final LocalConflictResolution? keep;
  final int dependentDiaryCount;

  bool matches(AccountConflict other) =>
      pending.id == other.pending.id &&
      latest.id == other.latest.id &&
      remote?.id == other.remote?.id &&
      remote?.version == other.remote?.version &&
      keep == other.keep &&
      dependentDiaryCount == other.dependentDiaryCount;
}

Json standaloneDiaryBody(Json entry, String id, String? recipeTitle) => {
  'id': id,
  'date': entry['date'],
  'origin': entry['origin'] == 'label' ? 'label' : 'manual',
  'name': entry['name'] ?? recipeTitle ?? 'Posiłek',
  'quantity': entry['quantity'],
  'unit': entry['unit'],
  'nutrition_snapshot': entry['nutrition_snapshot'],
};

class CachedAccount {
  const CachedAccount({
    this.records = const [],
    this.pending = const [],
    this.recipeTitles = const {},
    this.recipeIngredients = const {},
    this.cursor,
    this.syncedAt,
  });
  final List<CachedRecord> records;
  final List<PendingMutation> pending;
  final Map<String, String> recipeTitles;
  final Map<String, List<String>> recipeIngredients;
  final String? cursor;
  final DateTime? syncedAt;

  Iterable<Json> projected(ResourceKind kind) {
    final result = <String, Json>{
      for (final record in records)
        if (record.kind == kind && record.data != null) record.id: record.data!,
    };
    for (final mutation in pending.where((item) => item.kind == kind)) {
      if (mutation.preview case final data?) {
        result[mutation.resourceId] = data;
      } else {
        result.remove(mutation.resourceId);
      }
    }
    return result.values;
  }

  ProfileData? get profile {
    final profiles = projected(ResourceKind.profile);
    return profiles.isEmpty ? null : ProfileData.fromJson(profiles.last);
  }

  List<String> detectableExclusions(String recipeId) {
    final preferences = profile;
    final names = recipeIngredients[recipeId];
    if (preferences == null || names == null) return [];
    return {...preferences.allergens, ...preferences.excludedProducts}
        .where(
          (term) =>
              term.isNotEmpty &&
              names.any(
                (name) => name.toLowerCase().contains(term.toLowerCase()),
              ),
        )
        .toList();
  }

  List<PlannedMeal> planFor(String day) =>
      projected(ResourceKind.plan)
          .where((record) => record['date'] == day)
          .map(PlannedMeal.fromJson)
          .toList();

  List<DiaryMeal> diaryFor(String day) =>
      projected(ResourceKind.diary)
          .where((record) => record['date'] == day)
          .map(DiaryMeal.fromJson)
          .toList();

  int? targetFor(String day) {
    String? effective;
    int? target;
    for (final goal in projected(ResourceKind.goal)) {
      final date = goal['effective_from'] as String;
      if (date.compareTo(day) <= 0 &&
          (effective == null || date.compareTo(effective) > 0)) {
        effective = date;
        target = goal['daily_kcal_target'] as int?;
      }
    }
    for (final pendingProfile in pending.where(
      (item) => item.kind == ResourceKind.profile,
    )) {
      final changed = pendingProfile.body['daily_kcal_target'] as int?;
      final date = pendingProfile.body['goal_effective_from'] as String?;
      if (date != null &&
          date.compareTo(day) <= 0 &&
          (effective == null || date.compareTo(effective) >= 0)) {
        effective = date;
        target = changed;
      }
    }
    return target;
  }
}
