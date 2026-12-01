import 'package:get_it/get_it.dart';
import '../data/repositories/auth_repository_impl.dart';
import '../data/repositories/ride_repository_impl.dart';
import '../domain/repositories/auth_repository.dart';
import '../domain/repositories/ride_repository.dart';

final GetIt locator = GetIt.instance;

Future<void> configureDependencies() async {
  locator.registerLazySingleton<AuthRepository>(() => AuthRepositoryImpl());
  locator.registerLazySingleton<RideRepository>(() => RideRepositoryImpl());
}
