import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme.dart';
import '../models/place.dart';
import '../presentation/blocs/profile/profile_cubit.dart';
import '../services/api_service.dart';
import '../services/home_location_store.dart';
import '../widgets/banner_carousel.dart';
import 'home_location_screen.dart';
import 'location_picker_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _fallbackCenter = LatLng(12.9716, 77.5946);

  List<dynamic> _rides = [];
  List<dynamic> _banners = [];
  List<dynamic> _drivers = [];
  Place? _homeLocation;
  Place? _dropLocation;
  bool _locationGateShown = false;
  String _selectedCategory = 'sedan';
  bool _paying = false;

  @override
  void initState() {
    super.initState();
    context.read<ProfileCubit>().load();
    _loadHome();
    HomeLocationStore.load().then((place) {
      if (mounted && place != null) setState(() => _homeLocation = place);
    });
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _maybeShowLocationGate());
    _homePoll = Timer.periodic(
      const Duration(seconds: 10),
      (_) => _loadHome(),
    );
  }

  @override
  void dispose() {
    _homePoll?.cancel();
    super.dispose();
  }

  Future<bool> _requestLocationPermission() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      await Geolocator.openAppSettings();
      return false;
    }
    return permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
  }

  Future<void> _maybeShowLocationGate() async {
    if (_locationGateShown || !mounted) return;
    _locationGateShown = true;
    final permission = await Geolocator.checkPermission();
    final granted = permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
    if (granted) return;
    final saved = await HomeLocationStore.load();
    if (saved != null) return;
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => PopScope(
        canPop: false,
        child: _LocationPermissionSheet(
          onGrant: () async {
            final ok = await _requestLocationPermission();
            if (!ok) return;
            if (ctx.mounted) Navigator.of(ctx).pop();
            await _pickHomeLocation();
          },
          onManual: () async {
            if (ctx.mounted) Navigator.of(ctx).pop();
            await _pickHomeLocation();
          },
        ),
      ),
    );
  }

  Future<void> _pickHomeLocation() async {
    final place = await Navigator.of(context, rootNavigator: true).push<Place>(
      MaterialPageRoute(builder: (_) => const HomeLocationScreen()),
    );
    if (place != null && mounted) setState(() => _homeLocation = place);
  }

  bool _homeLoading = false;
  Timer? _homePoll;

  Future<void> _loadHome() async {
    if (_homeLoading) return;
    _homeLoading = true;
    final results = await Future.wait([
      ApiService.myRides(),
      ApiService.getBanners(),
      ApiService.drivers(),
    ]);
    if (!mounted) {
      _homeLoading = false;
      return;
    }
    setState(() {
      _rides = results[0];
      _banners = results[1];
      _drivers = results[2];
    });
    _homeLoading = false;
  }

  Map<String, dynamic>? _rideWithStatus(List<String> statuses) {
    for (final ride in _rides) {
      if (ride is! Map) continue;
      final map = ride.cast<String, dynamic>();
      if (statuses.contains(map['status'])) return map;
    }
    return null;
  }

  Future<void> _payRideNow(Map<String, dynamic> ride) async {
    if (_paying) return;
    setState(() => _paying = true);
    final result = await ApiService.payRide(ride['id'].toString());
    if (!mounted) return;
    setState(() => _paying = false);
    final error = result['error'] as String?;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error ?? 'Payment successful'),
        backgroundColor: error != null ? CarrColors.danger : CarrColors.success,
      ),
    );
    if (error == null) await _loadHome();
  }

  Future<void> _pickDrop({String category = 'sedan'}) async {
    final place = await Navigator.of(context, rootNavigator: true).push<Place>(
      MaterialPageRoute(
        builder: (_) => const LocationPickerScreen(title: 'Drop Location'),
      ),
    );
    if (place == null || !mounted) return;
    setState(() => _dropLocation = place);
    _openFinding(category);
  }

  Future<void> _searchRide() async {
    await _openFinding();
  }

  Future<void> _openFinding([String? category]) async {
    final vehicle = category ?? _selectedCategory;
    if (mounted) setState(() => _selectedCategory = vehicle);
    if (_dropLocation == null) {
      await _pickDrop(category: vehicle);
      return;
    }
    if (!mounted) return;
    final params = <String, String>{'category': vehicle};
    final pickup = _homeLocation;
    if (pickup != null) {
      params['pickup'] = pickup.fullAddress;
      params['pickupTitle'] = pickup.title;
      params['pLat'] = pickup.lat.toString();
      params['pLng'] = pickup.lng.toString();
    }
    final drop = _dropLocation;
    if (drop != null) {
      params['drop'] = drop.fullAddress;
      params['dropTitle'] = drop.title;
      params['dLat'] = drop.lat.toString();
      params['dLng'] = drop.lng.toString();
    }
    context.push(Uri(path: '/finding', queryParameters: params).toString());
  }

  LatLng get _mapCenter {
    final home = _homeLocation;
    if (home == null) return _fallbackCenter;
    return LatLng(home.lat, home.lng);
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, state) {
        final customer = state is ProfileLoaded ? state.customer : null;
        final activeRide =
            _rideWithStatus(['accepted', 'picked_up', 'in_progress']);
        final scheduledRide = _rideWithStatus(['scheduled']);

        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          body: SafeArea(
            bottom: false,
            child: Stack(
              children: [
                Positioned.fill(
                  child: RefreshIndicator(
                    onRefresh: _loadHome,
                    child: CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                          sliver: SliverList.list(
                            children: [
                              _topSection(context, customer?.name,
                                  customer?.profilePictureUrl),
                              const SizedBox(height: 12),
                              if (activeRide != null) ...[
                                _rideCard(context, activeRide, active: true),
                                const SizedBox(height: 14),
                              ],
                              if (scheduledRide != null) ...[
                                _rideCard(context, scheduledRide,
                                    active: false),
                                const SizedBox(height: 14),
                              ],
                              _locationCard(context),
                              const SizedBox(height: 12),
                              _rideTypes(context),
                              if (_banners.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                BannerCarousel(banners: _banners),
                              ],
                            ],
                          ),
                        ),
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: _mapSection(context, height: 380),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: 14,
                  bottom: 110,
                  child: Material(
                    color: CarrColors.card(context),
                    shape: const CircleBorder(),
                    elevation: 3,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _pickHomeLocation,
                      child: Padding(
                        padding: const EdgeInsets.all(11),
                        child: Icon(
                          Icons.my_location_rounded,
                          size: 21,
                          color: CarrColors.ink(context),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _topSection(BuildContext context, String? name, String? avatarUrl) {
    final ink = CarrColors.ink(context);
    final initial = (name == null || name.trim().isEmpty)
        ? 'C'
        : name.trim().substring(0, 1).toUpperCase();

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          right: -50,
          top: 50,
          child: IgnorePointer(
            child: Image.asset(
              'assets/home_screen_top_car.png',
              width: 250,
              fit: BoxFit.contain,
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: CarrColors.primary,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(
                    Icons.local_taxi_rounded,
                    color: Colors.black,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CaRR',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        //letterSpacing: -1,
                        //height: 1.0,
                        color: ink,
                      ),
                    ),
                    Transform.translate(
                      offset: const Offset(0, 1),
                      child: Text(
                        'Comfortable at rides & rate',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.0,
                          color: ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                _circleButton(
                  context,
                  icon: Icons.notifications_none_rounded,
                  badge: true,
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('No new notifications')),
                    );
                  },
                ),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: () => context.go('/profile'),
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: CarrColors.card(context),
                      shape: BoxShape.circle,
                      border: Border.all(color: CarrColors.line(context)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: avatarUrl == null
                        ? Center(
                            child: Text(
                              initial,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: ink,
                              ),
                            ),
                          )
                        : Image.network(
                            avatarUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Center(
                              child: Text(
                                initial,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: ink,
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 30),
            Padding(
              padding: const EdgeInsets.only(left: 15),
              child: SizedBox(
                width: 200,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Where are',
                      style: TextStyle(
                        fontSize: 34,
                        height: 1.05,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1,
                        color: ink,
                      ),
                    ),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: 'you ',
                            style: TextStyle(
                              fontSize: 34,
                              height: 1.1,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -1,
                              color: ink,
                            ),
                          ),
                          const TextSpan(
                            text: 'going?',
                            style: TextStyle(
                              fontSize: 34,
                              height: 1.1,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -1,
                              color: CarrColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      width: 86,
                      height: 6,
                      decoration: BoxDecoration(
                        color: CarrColors.primary,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    // const SizedBox(height: 14),
                    // Text(
                    //   'Book a comfortable ride in seconds.',
                    //   style: TextStyle(
                    //     fontSize: 12,
                    //     fontWeight: FontWeight.w600,
                    //     color: CarrColors.muted(context),
                    //   ),
                    // ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _circleButton(
    BuildContext context, {
    required IconData icon,
    required VoidCallback onTap,
    bool badge = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: CarrColors.card(context),
              shape: BoxShape.circle,
              border: Border.all(color: CarrColors.line(context)),
            ),
            child: Icon(icon, size: 22, color: CarrColors.ink(context)),
          ),
          if (badge)
            Positioned(
              right: 9,
              top: 9,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: CarrColors.danger,
                  shape: BoxShape.circle,
                  border:
                      Border.all(color: CarrColors.card(context), width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _locationCard(BuildContext context) {
    final ink = CarrColors.ink(context);
    final muted = CarrColors.muted(context);
    final line = CarrColors.line(context);
    final locationTitle = _homeLocation?.title.isNotEmpty == true
        ? _homeLocation!.title
        : 'Current Location';

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: line),
        boxShadow: [
          BoxShadow(
            color: Colors.black
                .withValues(alpha: CarrColors.isDark(context) ? 0.3 : 0.07),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        children: [
          InkWell(
            onTap: _pickHomeLocation,
            borderRadius: BorderRadius.circular(12),
            child: Row(
              children: [
                Icon(Icons.location_on_rounded, size: 22, color: ink),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pickup Location',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: muted,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        locationTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: ink,
                        ),
                      ),
                      if (_homeLocation?.subtitle.isNotEmpty == true &&
                          _homeLocation!.subtitle != _homeLocation!.title)
                        Text(
                          _homeLocation!.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: muted),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _pickHomeLocation,
                  child: Icon(Icons.gps_fixed_rounded, size: 21, color: ink),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 9, top: 1, bottom: 1),
            child: Column(
              children: List.generate(
                3,
                (_) => Container(
                  width: 2,
                  height: 2,
                  margin: const EdgeInsets.symmetric(vertical: 1.5),
                  color: line,
                ),
              ),
            ),
          ),
          InkWell(
            onTap: () => _pickDrop(),
            borderRadius: BorderRadius.circular(12),
            child: Row(
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  size: 22,
                  color: CarrColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Drop Location',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: muted,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        _dropLocation?.title ?? 'Enter Destination',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: _dropLocation == null ? muted : ink,
                        ),
                      ),
                      if (_dropLocation != null &&
                          _dropLocation!.subtitle.isNotEmpty &&
                          _dropLocation!.subtitle != _dropLocation!.title)
                        Text(
                          _dropLocation!.subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: muted),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, size: 24, color: muted),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _searchButton(context),
        ],
      ),
    );
  }

  Widget _searchButton(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: CarrColors.primary,
          foregroundColor: Colors.black,
          elevation: 0,
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        onPressed: _searchRide,
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              'Search Ride',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            SizedBox(width: 6),
            Icon(Icons.chevron_right_rounded, size: 20),
          ],
        ),
      ),
    );
  }

  String _vehicleAsset(Map<dynamic, dynamic> driver) {
    switch (driver['vehicle_category']?.toString()) {
      case 'bike':
        return 'assets/bike_from_top.png';
      case 'auto':
        return 'assets/auto_from_top.png';
      case 'mini':
        return 'assets/mini_from_top.png';
      case 'suv':
        return 'assets/suv_from_top.png';
      default:
        return 'assets/sedan_from_top.png';
    }
  }

  Marker _taxiMarker(Map<dynamic, dynamic> driver) {
    final seed = (driver['id']?.toString().hashCode ?? 0).abs();
    final angle = ((seed % 7) - 3) * 0.22;
    return Marker(
      point: LatLng(
        (driver['last_lat'] as num).toDouble(),
        (driver['last_lng'] as num).toDouble(),
      ),
      width: 46,
      height: 46,
      child: Transform.rotate(
        angle: angle,
        child: Image.asset(
          _vehicleAsset(driver),
          fit: BoxFit.contain,
        ),
      ),
    );
  }

  Widget _mapSection(BuildContext context, {double height = 260}) {
    final center = _mapCenter;
    final dark = CarrColors.isDark(context);
    final markers = <Marker>[
      for (final driver in _drivers)
        if (driver is Map &&
            driver['last_lat'] is num &&
            driver['last_lng'] is num)
          _taxiMarker(driver),
      Marker(
        point: center,
        width: 120,
        height: 120,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    CarrColors.primary.withValues(alpha: 0.40),
                    CarrColors.primary.withValues(alpha: 0.14),
                    CarrColors.primary.withValues(alpha: 0),
                  ],
                  stops: const [0.0, 0.55, 1.0],
                ),
              ),
            ),
            Image.asset(
              'assets/my_location.png',
              width: 46,
              height: 46,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.high,
            ),
          ],
        ),
      ),
    ];

    final page = Theme.of(context).scaffoldBackgroundColor;

    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        children: [
          FlutterMap(
            key: ValueKey('${center.latitude}-${center.longitude}'),
            options: MapOptions(
              initialCenter: center,
              initialZoom: 16,
              maxZoom: 19,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.none,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.carr.app',
                maxNativeZoom: 19,
                maxZoom: 19,
                retinaMode: RetinaMode.isHighDensity(context),
                tileBuilder: dark ? darkModeTileBuilder : null,
              ),
              MarkerLayer(markers: markers),
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 64,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [page, page.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rideTypes(BuildContext context) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      crossAxisCount: 5,
      childAspectRatio: 0.75,
      crossAxisSpacing: 8,
      mainAxisSpacing: 0,
      children: [
        _rideTypeCard(
          context,
          asset: 'assets/bike_from_top.png',
          title: 'Bike',
          selected: _selectedCategory == 'bike',
          onTap: () => _openFinding('bike'),
        ),
        _rideTypeCard(
          context,
          asset: 'assets/auto_from_top.png',
          title: 'Auto',
          selected: _selectedCategory == 'auto',
          onTap: () => _openFinding('auto'),
        ),
        _rideTypeCard(
          context,
          asset: 'assets/mini_from_top.png',
          title: 'Mini',
          selected: _selectedCategory == 'mini',
          onTap: () => _openFinding('mini'),
        ),
        _rideTypeCard(
          context,
          asset: 'assets/sedan_from_top.png',
          title: 'Sedan',
          selected: _selectedCategory == 'sedan',
          onTap: () => _openFinding('sedan'),
        ),
        _rideTypeCard(
          context,
          asset: 'assets/suv_from_top.png',
          title: 'SUV',
          selected: _selectedCategory == 'suv',
          onTap: () => _openFinding('suv'),
        ),
      ],
    );
  }

  Widget _rideTypeCard(
    BuildContext context, {
    required String asset,
    required String title,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    final ink = CarrColors.ink(context);

    return AspectRatio(
      aspectRatio: 1.0,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: selected
                ? CarrColors.primary.withValues(alpha: 0.14)
                : CarrColors.card(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? CarrColors.primary : CarrColors.line(context),
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Column(
            children: [
              Expanded(
                child: Image.asset(
                  asset,
                  width: double.infinity,
                  fit: BoxFit.contain,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rideCard(
    BuildContext context,
    Map<String, dynamic> ride, {
    required bool active,
  }) {
    final ink = CarrColors.ink(context);
    final muted = CarrColors.muted(context);
    final line = CarrColors.line(context);
    final pickup = ride['pickup_location'] ?? '';
    final drop = ride['drop_location'] ?? '';
    final status = (ride['status'] ?? '').toString();
    final finalFare = ((ride['final_fare'] ?? 0) as num).toDouble();
    final fare = finalFare > 0
        ? finalFare
        : ((ride['estimated_fare'] ?? 0) as num).toDouble();

    final inTrip = status == 'picked_up' || status == 'in_progress';
    final awaitingPayment = ride['awaiting_payment'] == true;
    final statusLabel = !active
        ? 'SCHEDULED'
        : awaitingPayment
            ? 'PAYMENT PENDING'
            : inTrip
                ? 'IN TRIP'
                : 'EN ROUTE';

    DateTime? scheduledAt;
    final scheduledRaw = ride['scheduled_for']?.toString();
    if (scheduledRaw != null && scheduledRaw.isNotEmpty) {
      var text = scheduledRaw;
      if (!text.endsWith('Z') && !RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(text)) {
        text = '${text}Z';
      }
      scheduledAt = DateTime.tryParse(text)?.toLocal();
    }

    String? scheduledLabel;
    if (scheduledAt != null) {
      final now = DateTime.now();
      final tomorrow = now.add(const Duration(days: 1));
      final bool sameDay = scheduledAt.year == now.year &&
          scheduledAt.month == now.month &&
          scheduledAt.day == now.day;
      final bool sameTomorrow = scheduledAt.year == tomorrow.year &&
          scheduledAt.month == tomorrow.month &&
          scheduledAt.day == tomorrow.day;
      final hour = scheduledAt.hour % 12 == 0 ? 12 : scheduledAt.hour % 12;
      final minute = scheduledAt.minute.toString().padLeft(2, '0');
      final meridiem = scheduledAt.hour < 12 ? 'AM' : 'PM';
      final time = '$hour:$minute $meridiem';
      if (sameDay) {
        scheduledLabel = 'Today · $time';
      } else if (sameTomorrow) {
        scheduledLabel = 'Tomorrow · $time';
      } else {
        scheduledLabel =
            '${scheduledAt.day}/${scheduledAt.month}/${scheduledAt.year} · $time';
      }
    }

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: CarrColors.isDark(context) ? 0.3 : 0.07,
            ),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                active ? 'Active ride' : 'Scheduled ride',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: muted,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: CarrColors.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  active ? '1 active' : '1 scheduled',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: CarrColors.primaryHover,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: CarrColors.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusLabel,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.4,
                    color: CarrColors.primaryHover,
                  ),
                ),
              ),
              if (active && ride['ride_pin'] != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: CarrColors.accent.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: CarrColors.accent.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock_outline,
                          size: 11, color: CarrColors.primaryHover),
                      const SizedBox(width: 4),
                      Text(
                        'PIN ${ride['ride_pin']}',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                          color: CarrColors.primaryHover,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const Spacer(),
              Text(
                '₹${fare.toStringAsFixed(0)}',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _ridePlaceRow(
            context,
            icon: Icons.trip_origin_rounded,
            color: CarrColors.primary,
            label: 'Pickup',
            title: (ride['pickup_title'] ?? '').toString(),
            address: pickup.toString(),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Container(width: 2, height: 14, color: line),
          ),
          _ridePlaceRow(
            context,
            icon: Icons.location_on_rounded,
            color: CarrColors.danger,
            label: 'Drop',
            title: (ride['drop_title'] ?? '').toString(),
            address: drop.toString(),
          ),
          if (scheduledLabel != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: CarrColors.card(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: line),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 12,
                        color: muted,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        scheduledLabel,
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          if (active && awaitingPayment) ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _paying ? null : () => _payRideNow(ride),
                icon: const Icon(Icons.payment_rounded, size: 18),
                label: Text(
                  _paying
                      ? 'Paying...'
                      : 'Pay Now · ₹${fare.toStringAsFixed(0)}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: CarrColors.success,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => context.go(
                '/tracking/${ride['id']}'
                '?pickup=${Uri.encodeComponent('$pickup')}'
                '&drop=${Uri.encodeComponent('$drop')}',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: CarrColors.primary,
                foregroundColor: Colors.black,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                active ? 'Track Ride' : 'View Ride',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ridePlaceRow(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String label,
    required String title,
    required String address,
  }) {
    final headline = title.isNotEmpty ? title : address;
    final sub = title.isNotEmpty && title != address ? address : null;
    return Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: CarrColors.muted(context),
                ),
              ),
              Text(
                headline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: CarrColors.ink(context),
                ),
              ),
              if (sub != null)
                Text(
                  sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style:
                      TextStyle(fontSize: 11, color: CarrColors.muted(context)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LocationPermissionSheet extends StatelessWidget {
  final Future<void> Function() onGrant;
  final Future<void> Function() onManual;

  const _LocationPermissionSheet(
      {required this.onGrant, required this.onManual});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: Material(
        color: CarrColors.card(context),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              children: [
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFFFD95C), CarrColors.primary],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: -28,
                  top: -30,
                  child: IgnorePointer(
                    child: Icon(
                      Icons.my_location_rounded,
                      size: 130,
                      color: Colors.black.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black.withValues(alpha: 0.14),
                        ),
                        child: const Icon(
                          Icons.my_location_rounded,
                          size: 24,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Enable Location Access',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: Colors.black,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Get picked up faster and see nearby drivers with your precise location',
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.35,
                                color: Color(0xEB000000),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: onGrant,
                      icon: const Icon(Icons.near_me_rounded, size: 19),
                      label: const Text(
                        'Grant Location Permission',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CarrColors.primary,
                        foregroundColor: Colors.black,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: onManual,
                      style: TextButton.styleFrom(
                        foregroundColor: CarrColors.muted(context),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: CarrColors.line(context)),
                        ),
                      ),
                      child: const Text(
                        'Enter location manually',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
