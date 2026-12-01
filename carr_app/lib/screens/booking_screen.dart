import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../models/place.dart';
import '../presentation/blocs/booking/booking_bloc.dart';
import '../services/home_location_store.dart';
import 'location_picker_screen.dart';

class BookingScreen extends StatefulWidget {
  final String initialRideType;
  final String initialCategory;
  final Place? initialPickup;
  final Place? initialDrop;
  const BookingScreen({
    super.key,
    this.initialRideType = 'local',
    this.initialCategory = 'sedan',
    this.initialPickup,
    this.initialDrop,
  });

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  late String rideType = widget.initialRideType;
  late String vehicleCategory = widget.initialCategory;
  String payment = 'cash';
  bool scheduleRide = false;
  DateTime? _scheduledAt;
  Place? _pickup;
  Place? _drop;

  @override
  void initState() {
    super.initState();
    _pickup = widget.initialPickup;
    _drop = widget.initialDrop;
    if (_pickup == null) {
      HomeLocationStore.load().then((place) {
        if (!mounted || place == null || _pickup != null) return;
        setState(() => _pickup = place);
        if (_drop != null) _refreshEstimate();
      });
    } else if (_drop != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refreshEstimate());
    }
  }

  Future<void> _pickLocation(bool pickup) async {
    final place = await Navigator.push<Place>(
      context,
      MaterialPageRoute(
        builder: (_) => LocationPickerScreen(
          title: pickup ? 'Pickup' : 'Drop',
          initial: pickup ? _pickup : _drop,
        ),
      ),
    );
    if (place == null || !mounted) return;
    setState(() {
      if (pickup) {
        _pickup = place;
      } else {
        _drop = place;
      }
    });
    _refreshEstimate();
  }

  void _refreshEstimate() {
    final pickup = _pickup;
    final drop = _drop;
    if (pickup == null || drop == null) return;
    context.read<BookingBloc>().add(EstimateRequest(
          pickupLat: pickup.lat,
          pickupLng: pickup.lng,
          dropLat: drop.lat,
          dropLng: drop.lng,
          rideType: rideType,
          vehicleCategory: vehicleCategory,
        ));
  }

  void _book() {
    final pickup = _pickup;
    final drop = _drop;
    final state = context.read<BookingBloc>().state;
    if (pickup == null || drop == null || state is! BookingEstimated) return;
    final estimate = state.estimate;
    context.read<BookingBloc>().add(BookRequest(
          pickup: pickup.fullAddress,
          drop: drop.fullAddress,
          pickupTitle: pickup.title,
          dropTitle: drop.title,
          pickupLat: pickup.lat,
          pickupLng: pickup.lng,
          dropLat: drop.lat,
          dropLng: drop.lng,
          rideType: rideType,
          vehicleCategory: vehicleCategory,
          fare: (estimate['estimated_fare'] as num?)?.toDouble() ?? 0,
          payment: payment,
          distanceKm: (estimate['distance_km'] as num?)?.toDouble(),
          durationMinutes: (estimate['duration_minutes'] as num?)?.toInt(),
          scheduledFor: scheduleRide ? _scheduledAt : null,
        ));
  }

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CarrColors.line(context)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }

  String _vehicleAsset(String category) {
    switch (category) {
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

  Widget _option({
    required String title,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? CarrColors.accent : CarrColors.card(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? CarrColors.accent : CarrColors.line(context),
            ),
          ),
          child: Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: selected ? Colors.white : CarrColors.ink(context),
            ),
          ),
        ),
      ),
    );
  }

  Widget _locationTile({
    required IconData icon,
    required Color color,
    required String label,
    required String value,
    String? sub,
    required VoidCallback onTap,
  }) {
    final muted = CarrColors.muted(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      color: muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    value,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (sub != null && sub.isNotEmpty && sub != value)
                    Text(
                      sub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: muted),
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: muted),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = CarrColors.muted(context);
    return BlocConsumer<BookingBloc, BookingState>(
      listener: (context, state) {
        if (state is BookingSuccess) {
          final rideId = state.result['ride_id'];
          final pickup = _pickup?.fullAddress ?? '';
          final drop = _drop?.fullAddress ?? '';
          setState(() {
            _pickup = null;
            _drop = null;
          });
          context.read<BookingBloc>().add(const ResetBooking());
          context.push(
            '/tracking/$rideId'
            '?pickup=${Uri.encodeComponent(pickup)}'
            '&drop=${Uri.encodeComponent(drop)}',
          );
        }
      },
      builder: (context, state) {
        final estimating = state is BookingEstimating;
        final submitting = state is BookingSubmitting;
        final estimate = state is BookingEstimated ? state.estimate : null;
        final error = state is BookingFailure ? state.message : null;
        final fare = (estimate?['estimated_fare'] as num?)?.toDouble() ?? 0;
        final ready = _pickup != null && _drop != null && estimate != null;

        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
            title: const Text('Book Ride'),
            elevation: 0,
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          ),
          body: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            children: [
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Vehicle',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _option(
                          title: 'Bike',
                          selected: vehicleCategory == 'bike',
                          onTap: () {
                            setState(() {
                              vehicleCategory = 'bike';
                              if (rideType == 'city_to_city') {
                                rideType = 'local';
                              }
                            });
                            _refreshEstimate();
                          },
                        ),
                        const SizedBox(width: 10),
                        _option(
                          title: 'Auto',
                          selected: vehicleCategory == 'auto',
                          onTap: () {
                            setState(() {
                              vehicleCategory = 'auto';
                              if (rideType == 'city_to_city') {
                                rideType = 'local';
                              }
                            });
                            _refreshEstimate();
                          },
                        ),
                        const SizedBox(width: 10),
                        _option(
                          title: 'Mini',
                          selected: vehicleCategory == 'mini',
                          onTap: () {
                            setState(() => vehicleCategory = 'mini');
                            _refreshEstimate();
                          },
                        ),
                        const SizedBox(width: 10),
                        _option(
                          title: 'Sedan',
                          selected: vehicleCategory == 'sedan',
                          onTap: () {
                            setState(() => vehicleCategory = 'sedan');
                            _refreshEstimate();
                          },
                        ),
                        const SizedBox(width: 10),
                        _option(
                          title: 'SUV',
                          selected: vehicleCategory == 'suv',
                          onTap: () {
                            setState(() => vehicleCategory = 'suv');
                            _refreshEstimate();
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Ride type',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _option(
                          title: 'Local',
                          selected: rideType == 'local',
                          onTap: () {
                            setState(() => rideType = 'local');
                            _refreshEstimate();
                          },
                        ),
                        if (vehicleCategory == 'mini' ||
                            vehicleCategory == 'sedan' ||
                            vehicleCategory == 'suv') ...[
                          const SizedBox(width: 10),
                        ],
                        if (vehicleCategory == 'mini' ||
                            vehicleCategory == 'sedan' ||
                            vehicleCategory == 'suv')
                          _option(
                            title: 'City to City',
                            selected: rideType == 'city_to_city',
                            onTap: () {
                              setState(() => rideType = 'city_to_city');
                              _refreshEstimate();
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Route',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    _locationTile(
                      icon: Icons.trip_origin,
                      color: CarrColors.brand(context),
                      label: 'Pickup',
                      value: _pickup?.title ?? 'Choose pickup location',
                      sub: _pickup?.subtitle,
                      onTap: () => _pickLocation(true),
                    ),
                    Divider(height: 1, color: CarrColors.line(context)),
                    _locationTile(
                      icon: Icons.flag,
                      color: CarrColors.warning,
                      label: 'Drop',
                      value: _drop?.title ?? 'Choose drop location',
                      sub: _drop?.subtitle,
                      onTap: () => _pickLocation(false),
                    ),
                  ],
                ),
              ),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'When',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _option(
                          title: 'Now',
                          selected: !scheduleRide,
                          onTap: () => setState(() => scheduleRide = false),
                        ),
                        const SizedBox(width: 10),
                        _option(
                          title: 'Schedule',
                          selected: scheduleRide,
                          onTap: () => setState(() => scheduleRide = true),
                        ),
                      ],
                    ),
                    if (scheduleRide) ...[
                      const SizedBox(height: 12),
                      InkWell(
                        onTap: () async {
                          final now = DateTime.now();
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: now.add(const Duration(hours: 1)),
                            firstDate: now,
                            lastDate: now.add(const Duration(days: 7)),
                          );
                          if (picked == null) return;
                          if (!context.mounted) return;
                          final time = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay.fromDateTime(
                              picked.add(const Duration(hours: 1)),
                            ),
                          );
                          if (time == null || !mounted) return;
                          setState(() {
                            _scheduledAt = DateTime(
                              picked.year,
                              picked.month,
                              picked.day,
                              time.hour,
                              time.minute,
                            );
                          });
                        },
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            border: Border.all(color: CarrColors.line(context)),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.schedule_rounded, size: 18),
                              const SizedBox(width: 10),
                              Text(
                                _scheduledAt == null
                                    ? 'Select date & time'
                                    : '${_scheduledAt!.toLocal().toString().split(' ')[0]} '
                                        '${TimeOfDay.fromDateTime(_scheduledAt!).format(context)}',
                                style: const TextStyle(fontSize: 14),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (estimate != null) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Image.asset(
                                _vehicleAsset(vehicleCategory),
                                width: 44,
                                height: 44,
                                fit: BoxFit.contain,
                              ),
                              const SizedBox(width: 8),
                              const Text(
                                'Estimated fare',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            '₹${fare.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: Colors.green,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${estimate['distance_km']} km • '
                        '${estimate['duration_minutes']} min • '
                        '${estimate['provider'] ?? 'OSRM'}',
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    ] else if (!estimating &&
                        _pickup != null &&
                        _drop != null) ...[
                      const Text(
                        'Select ride type to see estimate',
                        style: TextStyle(fontSize: 12, color: Colors.black45),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    backgroundColor: CarrColors.accent,
                    foregroundColor: Colors.white,
                    elevation: 6,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    shadowColor: CarrColors.accent.withValues(alpha: 0.3),
                  ),
                  onPressed: (ready && !submitting) ? _book : null,
                  child: submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Book Ride',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 12),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    error,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
