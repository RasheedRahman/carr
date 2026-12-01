import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../core/service_locator.dart';
import '../core/theme.dart';
import '../domain/repositories/driver_repository.dart';
import '../domain/usecases/driver_usecases.dart';
import '../presentation/blocs/driver/driver_bloc.dart';
import '../presentation/blocs/earnings/earnings_cubit.dart';
import '../screens/auth_screen.dart';
import '../screens/driver_home.dart';
import '../screens/driver_rides_screen.dart';
import '../screens/earnings_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/rates_screen.dart';
import '../screens/ride_details_screen.dart';
import '../services/api_service.dart';
import '../widgets/ride_alert_watcher.dart';

final GoRouter driverRouter = GoRouter(
  initialLocation: '/',
  redirect: (context, state) {
    final loggedIn =
        DriverApiService.token != null && DriverApiService.token!.isNotEmpty;
    final onAuth = state.matchedLocation == '/auth';
    if (!loggedIn && !onAuth) return '/auth';
    if (loggedIn && onAuth) return '/';
    return null;
  },
  routes: [
    GoRoute(
        path: '/auth', builder: (context, state) => const DriverAuthScreen()),
    GoRoute(
      path: '/ride-details',
      builder: (context, state) {
        final extra = state.extra;
        final ride =
            extra is Map ? extra.cast<String, dynamic>() : <String, dynamic>{};
        return RideDetailsScreen(ride: ride);
      },
    ),
    ShellRoute(
      builder: (context, state, child) => BlocProvider(
        create: (_) {
          final repo = locator.get<DriverRepository>();
          return DriverBloc(
            loadDriver: LoadDriver(repo),
            pendingRides: PendingRides(repo),
            toggleAvailability: ToggleAvailability(repo),
            shareLocation: ShareLocation(repo),
            acceptRideUseCase: AcceptRideUseCase(repo),
            declineRideUseCase: DeclineRideUseCase(repo),
            completeRideUseCase: CompleteRideUseCase(repo),
          );
        },
        child: RideAlertWatcher(child: DriverNavShell(child: child)),
      ),
      routes: [
        GoRoute(path: '/', builder: (context, state) => const DriverHome()),
        GoRoute(
            path: '/rides',
            builder: (context, state) => const DriverRidesScreen()),
        GoRoute(
            path: '/profile',
            builder: (context, state) => const DriverProfileScreen()),
        GoRoute(
            path: '/rates',
            builder: (context, state) => const DriverRatesScreen()),
        GoRoute(
          path: '/earnings',
          builder: (context, state) => BlocProvider(
            create: (_) => EarningsCubit(
              completedRides: CompletedRides(locator.get<DriverRepository>()),
            ),
            child: const EarningsScreen(),
          ),
        ),
      ],
    ),
  ],
);

class DriverNavShell extends StatelessWidget {
  final Widget child;
  const DriverNavShell({super.key, required this.child});

  int _indexFromLocation(String location) {
    if (location == '/rides' || location.startsWith('/rides')) return 1;
    if (location == '/earnings' || location.startsWith('/earnings')) return 2;
    if (location == '/rates' || location.startsWith('/rates')) return 3;
    if (location == '/profile' || location.startsWith('/profile')) return 4;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final index = _indexFromLocation(location);
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(child: child),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Container(
                decoration: BoxDecoration(
                  color: CarrColors.card(context),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: CarrColors.line(context)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: CarrColors.isDark(context) ? 0.3 : 0.06,
                      ),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: BottomNavigationBar(
                    currentIndex: index,
                    onTap: (index) {
                      switch (index) {
                        case 0:
                          context.go('/');
                        case 1:
                          context.go('/rides');
                        case 2:
                          context.go('/earnings');
                        case 3:
                          context.go('/rates');
                        case 4:
                          context.go('/profile');
                      }
                    },
                    type: BottomNavigationBarType.fixed,
                    backgroundColor: Colors.transparent,
                    elevation: 0,
                    selectedItemColor: CarrColors.accent,
                    unselectedItemColor: CarrColors.muted(context),
                    selectedLabelStyle: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                    unselectedLabelStyle: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                    items: const [
                      BottomNavigationBarItem(
                        icon: Icon(Icons.home_rounded),
                        label: 'Home',
                      ),
                      BottomNavigationBarItem(
                        icon: Icon(Icons.receipt_long_rounded),
                        label: 'Rides',
                      ),
                      BottomNavigationBarItem(
                        icon: Icon(Icons.account_balance_wallet_rounded),
                        label: 'Earnings',
                      ),
                      BottomNavigationBarItem(
                        icon: Icon(Icons.price_change_rounded),
                        label: 'Rates',
                      ),
                      BottomNavigationBarItem(
                        icon: Icon(Icons.person_rounded),
                        label: 'Profile',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
