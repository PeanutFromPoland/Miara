import '../api/api_client.dart';
import 'account_models.dart';

class SavedRecipeSearch {
  const SavedRecipeSearch(
    this.query,
    this.filter,
    this.results,
    this.warnings,
    this.savedAt,
  );

  final String query;
  final String filter;
  final List<RecipeSearchResult> results;
  final List<String> warnings;
  final DateTime savedAt;

  factory SavedRecipeSearch.fromJson(Json json) => SavedRecipeSearch(
    json['query'] as String,
    json['filter'] as String,
    (json['results'] as List)
        .cast<Json>()
        .map(RecipeSearchResult.fromJson)
        .toList(),
    (json['warnings'] as List).cast<String>(),
    DateTime.parse(json['saved_at'] as String),
  );

  Json toJson() => {
    'query': query,
    'filter': filter,
    'results': results.map((result) => result.raw).toList(),
    'warnings': warnings,
    'saved_at': savedAt.toIso8601String(),
  };
}

class RecipeDetails {
  RecipeDetails.fromJson(Json data, Json estimate, {this.fromDevice = false})
    : sourceUrl = (data['source'] as Map?)?['url'] as String?,
      ingredients = (data['ingredients'] as List?)?.map(_ingredient).toList(),
      instructions = (data['instructions'] as List?)
          ?.map(_instruction)
          .toList(),
      missing = (data['missing'] as List? ?? const [])
          .map((item) => item.toString())
          .toList(),
      isProposal = (data['provenance'] as Map?)?['kind'] == 'proposal',
      nutrition = Nutrition.fromJson(
        estimate['estimate_per_serving'] ?? estimate,
      );

  final String? sourceUrl;
  final List<String>? ingredients;
  final List<String>? instructions;
  final List<String> missing;
  final bool isProposal;
  final Nutrition nutrition;
  final bool fromDevice;

  static String _ingredient(Object? value) {
    if (value is! Map) return value.toString();
    return '${value['name'] ?? 'Składnik'} · ${value['quantity'] ?? 'brak ilości'} ${value['unit'] ?? ''}';
  }

  static String _instruction(Object? value) => value is Map
      ? (value['text'] ?? value['instruction'] ?? value).toString()
      : value.toString();

  static List<String> ingredientNames(Json data) =>
      (data['ingredients'] as List? ?? const [])
          .whereType<Map>()
          .map((ingredient) => ingredient['name'])
          .whereType<String>()
          .toList();
}
