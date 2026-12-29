import 'package:app/app/core/router/app_router_provider.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

List<String> pageStackOf(ProviderContainer container) => [
  for (final page in container.read(appRouterProvider).stack) page.name!,
];
