import 'package:get_it/get_it.dart';
import '../data/repositories/driver_repository_impl.dart';
import '../domain/repositories/driver_repository.dart';

final GetIt locator = GetIt.instance;

Future<void> configureDependencies() async {
  locator.registerLazySingleton<DriverRepository>(() => DriverRepositoryImpl());
}
