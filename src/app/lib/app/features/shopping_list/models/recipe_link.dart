import 'package:dart_mappable/dart_mappable.dart';

part 'recipe_link.mapper.dart';

@MappableClass()
class RecipeLink with RecipeLinkMappable {
  const RecipeLink({required this.recipeId, required this.recipeName});

  final String recipeId;
  final String recipeName;
}
