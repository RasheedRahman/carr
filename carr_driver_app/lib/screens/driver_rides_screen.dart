import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/theme.dart';
import '../presentation/blocs/driver/driver_bloc.dart';
import '../presentation/widgets/skeleton_wrapper.dart';
import '../widgets/completed_ride_card.dart';
import '../services/api_service.dart';

class DriverRidesScreen extends StatefulWidget {
  final bool todayOnly;
  const DriverRidesScreen({super.key, this.todayOnly = false});

  @override
  State<DriverRidesScreen> createState() => _DriverRidesScreenState();
}

class _DriverRidesScreenState extends State<DriverRidesScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _rides = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DriverRidesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.todayOnly != widget.todayOnly) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final rides = await DriverApiService.completedRides();
    if (!mounted) return;
    final completed =
        rides.whereType<Map>().map((r) => r.cast<String, dynamic>()).toList()
          ..sort((a, b) {
            final left = _parseTime(a['completed_at']) ?? DateTime(1970);
            final right = _parseTime(b['completed_at']) ?? DateTime(1970);
            return right.compareTo(left);
          });
    setState(() {
      _rides = widget.todayOnly
          ? completed.where((ride) {
              final time = _parseTime(ride['completed_at']);
              return time != null && _isToday(time);
            }).toList()
          : completed;
      _loading = false;
    });
  }

  bool _isToday(DateTime value) {
    final now = DateTime.now();
    return value.year == now.year &&
        value.month == now.month &&
        value.day == now.day;
  }

  DateTime? _parseTime(dynamic value) {
    final raw = value?.toString();
    if (raw == null || raw.isEmpty) return null;
    final hasZone = raw.endsWith('Z') || raw.contains('+');
    return DateTime.tryParse(hasZone ? raw : '${raw}Z')?.toLocal();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.todayOnly ? "Today's Rides" : 'My Rides'),
        actions: [
          IconButton(
            onPressed: _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
          children: [
            BlocBuilder<DriverBloc, DriverState>(
              builder: (context, state) {
                final active = state is DriverReady
                    ? state.activeRides
                    : const <Map<String, dynamic>>[];
                if (active.isEmpty) return const SizedBox.shrink();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _SectionTitle('Active rides'),
                    const SizedBox(height: 10),
                    ...active.map(
                      (ride) => _ActiveRideTile(ride: ride),
                    ),
                    const SizedBox(height: 20),
                  ],
                );
              },
            ),
            _SectionTitle(
                widget.todayOnly ? "Today's rides" : 'Completed rides'),
            const SizedBox(height: 10),
            SkeletonWrapper(
              loading: _loading,
              skeletonChild: Column(
                children: List.generate(
                  4,
                  (_) => const _SkeletonRideTile(),
                ),
              ),
              child: _rides.isEmpty
                  ? Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 26,
                      ),
                      decoration: BoxDecoration(
                        color: CarrColors.card(context),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: CarrColors.line(context)),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.route_outlined,
                            size: 28,
                            color: CarrColors.muted(context),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            widget.todayOnly
                                ? 'No rides completed today'
                                : 'No completed rides yet',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: CarrColors.ink(context),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.todayOnly
                                ? 'Trips you complete today will appear here.'
                                : 'Your finished trips will appear here.',
                            style: TextStyle(
                              fontSize: 12,
                              color: CarrColors.muted(context),
                            ),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        for (final ride in _rides) ...[
                          CompletedRideCard(ride: ride),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SkeletonRideTile extends StatelessWidget {
  const _SkeletonRideTile();
  @override
  Widget build(BuildContext context) {
    final line = CarrColors.line(context);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          Row(children: [
            SizedBox(height: 12, width: 70),
            Spacer(),
            SizedBox(height: 14, width: 46),
          ]),
          SizedBox(height: 12),
          SizedBox(height: 12, width: double.infinity),
          SizedBox(height: 6),
          SizedBox(height: 12, width: double.infinity),
          SizedBox(height: 10),
          SizedBox(height: 26, width: 150),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w800,
        color: CarrColors.ink(context),
      ),
    );
  }
}

class _ActiveRideTile extends StatelessWidget {
  final Map<String, dynamic> ride;
  const _ActiveRideTile({required this.ride});

  @override
  Widget build(BuildContext context) {
    final fare = ((ride['estimated_fare'] ?? 0) as num).toDouble();
    final pin = ride['ride_pin']?.toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: CarrColors.primary.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${ride['pickup_title'] ?? ride['pickup_location']} → ${ride['drop_title'] ?? ride['drop_location']}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: CarrColors.ink(context),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '₹${fare.toStringAsFixed(0)}',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: CarrColors.ink(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _Chip(label: (ride['status'] ?? 'active').toString()),
              if (pin != null && ride['pin_verified'] != true)
                _Chip(label: 'PIN $pin'),
            ],
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  const _Chip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: CarrColors.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: CarrColors.primaryHover,
        ),
      ),
    );
  }
}
