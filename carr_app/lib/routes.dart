import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'core/service_locator.dart';
import 'core/theme.dart';
import 'models/place.dart';
import 'domain/repositories/auth_repository.dart';
import 'domain/repositories/ride_repository.dart';
import 'domain/usecases/auth_usecases.dart';
import 'domain/usecases/ride_usecases.dart';
import 'presentation/blocs/auth/auth_cubit.dart';
import 'presentation/blocs/booking/booking_bloc.dart';
import 'presentation/blocs/history/history_cubit.dart';
import 'presentation/blocs/profile/profile_cubit.dart';
import 'presentation/blocs/tracking/tracking_bloc.dart';
import 'presentation/blocs/wallet/wallet_cubit.dart';
import 'screens/wallet_screen.dart';
import 'services/api_service.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/booking_screen.dart';
import 'screens/finding_drivers_screen.dart';
import 'screens/ride_history_screen.dart';
import 'screens/ride_details_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/ride_tracking_screen.dart';

final GoRouter router = GoRouter(
  redirect: (context, state) {
    final token = ApiService.token;
    final isAuth = token != null && token.isNotEmpty;
    final isLoginRoute = state.matchedLocation == '/auth';
    if (!isAuth && !isLoginRoute) return '/auth';
    if (isAuth && isLoginRoute) return '/';
    return null;
  },
  routes: [
    GoRoute(
      path: '/auth',
      builder: (context, state) => BlocProvider(
        create: (_) {
          final repo = locator.get<AuthRepository>();
          return AuthCubit(
            login: Login(repo),
            register: Register(repo),
            fetchMe: FetchMe(repo),
            logout: Logout(repo),
            getToken: GetToken(repo),
          );
        },
        child: AuthScreen(onLoggedIn: () {
          router.refresh();
        }),
      ),
    ),
    ShellRoute(
      builder: (context, state, child) {
        final authRepo = locator.get<AuthRepository>();
        final rideRepo = locator.get<RideRepository>();
        return MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) => ProfileCubit(
                fetchMe: FetchMe(authRepo),
                logout: Logout(authRepo),
              ),
            ),
            BlocProvider(
              create: (_) => HistoryCubit(myRides: MyRides(rideRepo), rateRide: RateRide(rideRepo)),
            ),
          ],
          child: MainNavShell(child: child),
        );
      },
      routes: [
        GoRoute(path: '/', builder: (context, state) => const HomeScreen()),
        GoRoute(
            path: '/history',
            builder: (context, state) => const RideHistoryScreen()),
        GoRoute(
          path: '/wallet',
          builder: (context, state) => BlocProvider(
            create: (_) {
              final repo = locator.get<AuthRepository>();
              return WalletCubit(getWallet: GetWallet(repo));
            },
            child: const WalletScreen(),
          ),
        ),
        GoRoute(
            path: '/profile',
            builder: (context, state) => ProfileScreen(onLogout: () {
                  router.refresh();
                })),
      ],
    ),
    GoRoute(
      path: '/history/ride',
      builder: (context, state) {
        final extra = state.extra;
        final ride = extra is Map
            ? extra.cast<String, dynamic>()
            : <String, dynamic>{};
        return RideDetailsScreen(ride: ride);
      },
    ),
    GoRoute(
      path: '/finding',
      builder: (context, state) => FindingDriversScreen(
        initialCategory: state.uri.queryParameters['category'] ?? 'sedan',
        initialPickup: _placeFromQuery(
            state.uri.queryParameters, 'pickup', 'pLat', 'pLng'),
        initialDrop:
            _placeFromQuery(state.uri.queryParameters, 'drop', 'dLat', 'dLng'),
      ),
    ),
    GoRoute(
      path: '/book',
      builder: (context, state) => BlocProvider(
        create: (_) {
          final repo = locator.get<RideRepository>();
          return BookingBloc(
              estimateRide: EstimateRide(repo), bookRide: BookRide(repo));
        },
        child: BookingScreen(
          initialRideType: state.uri.queryParameters['type'] ?? 'local',
          initialCategory: state.uri.queryParameters['category'] ?? 'sedan',
          initialPickup: _placeFromQuery(
              state.uri.queryParameters, 'pickup', 'pLat', 'pLng'),
          initialDrop: _placeFromQuery(
              state.uri.queryParameters, 'drop', 'dLat', 'dLng'),
        ),
      ),
    ),
    GoRoute(
      path: '/tracking/:rideId',
      builder: (context, state) {
        final rideId = state.pathParameters['rideId']!;
        return BlocProvider(
          create: (_) {
            final repo = locator.get<RideRepository>();
            return TrackingBloc(
              rideTracking: RideTracking(repo),
              loadRideRoute: LoadRideRoute(repo),
              cancelRide: CancelRide(repo),
              rateRide: RateRide(repo),
              sendRideSos: SendRideSos(repo),
              createRideShareLink: CreateRideShareLink(repo),
              payRide: PayRide(repo),
            );
          },
          child: RideTrackingScreen(
            rideId: rideId,
            pickup: state.uri.queryParameters['pickup'],
            drop: state.uri.queryParameters['drop'],
          ),
        );
      },
    ),
  ],
);

class MainNavShell extends StatelessWidget {
  final Widget child;
  const MainNavShell({super.key, required this.child});

  int _indexFromLocation(String location) {
    if (location == '/history' || location.startsWith('/history')) return 1;
    if (location == '/wallet' || location.startsWith('/wallet')) return 2;
    if (location == '/profile' || location.startsWith('/profile')) return 3;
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
                          context.go('/history');
                        case 2:
                          context.go('/wallet');
                        case 3:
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
                        label: 'Bookings',
                      ),
                      BottomNavigationBarItem(
                        icon: Icon(Icons.account_balance_wallet_rounded),
                        label: 'Wallet',
                      ),
                      BottomNavigationBarItem(
                        icon: Icon(Icons.more_horiz_rounded),
                        label: 'More',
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

Place? _placeFromQuery(
    Map<String, String> query, String labelKey, String latKey, String lngKey) {
  final label = query[labelKey];
  final lat = double.tryParse(query[latKey] ?? '');
  final lng = double.tryParse(query[lngKey] ?? '');
  if (label == null || label.isEmpty || lat == null || lng == null) return null;
  final title = query['${labelKey}Title'] ?? label;
  return Place(label: title, subtitle: label, lat: lat, lng: lng);
}
