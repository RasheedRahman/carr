import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../presentation/blocs/history/history_cubit.dart';
import '../presentation/widgets/skeleton_wrapper.dart';

class RideHistoryScreen extends StatefulWidget {
  const RideHistoryScreen({super.key});

  @override
  State<RideHistoryScreen> createState() => _RideHistoryScreenState();
}

class _RideHistoryScreenState extends State<RideHistoryScreen> {
  @override
  void initState() {
    super.initState();
    context.read<HistoryCubit>().load();
  }

  Color _statusColor(BuildContext context, String status) {
    switch (status) {
      case 'completed':
        return CarrColors.success;
      case 'cancelled':
        return CarrColors.danger;
      case 'pending':
        return CarrColors.warning;
      case 'accepted':
      case 'picked_up':
      case 'in_progress':
        return CarrColors.brand(context);
      default:
        return CarrColors.muted(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = CarrColors.muted(context);
    return BlocBuilder<HistoryCubit, HistoryState>(
      builder: (context, state) {
        final loading = state is HistoryInitial || state is HistoryLoading;
        final rides = state is HistoryLoaded ? state.rides : const [];
        final error = state is HistoryFailure ? state.message : null;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Ride History'),
            actions: [
              IconButton(
                onPressed: () => context.read<HistoryCubit>().load(),
                icon: const Icon(Icons.refresh),
              )
            ],
          ),
          body: SkeletonWrapper(
            loading: loading,
            skeletonChild: ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
              itemCount: 5,
              itemBuilder: (context, index) => const Card(
                margin: EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(radius: 10),
                          SizedBox(width: 8),
                          Text('COMPLETED',
                              style: TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 10)),
                          Spacer(),
                          SizedBox(
                              width: 40,
                              height: 12.2,
                              child: DecoratedBox(decoration: BoxDecoration())),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            child: error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          error,
                          style: const TextStyle(color: CarrColors.danger),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () => context.read<HistoryCubit>().load(),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  )
                : rides.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.history, size: 48, color: muted),
                            const SizedBox(height: 12),
                            Text('No rides yet. Book your first ride!',
                                style: TextStyle(color: muted)),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => context.read<HistoryCubit>().load(),
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
                          itemCount: rides.length,
                          itemBuilder: (context, index) => _RideHistoryCard(
                              ride: rides[index], statusColor: _statusColor),
                        ),
                      ),
          ),
        );
      },
    );
  }
}

class _RideHistoryCard extends StatelessWidget {
  final Map<String, dynamic> ride;
  final Color Function(BuildContext context, String status) statusColor;

  const _RideHistoryCard({
    required this.ride,
    required this.statusColor,
  });

  @override
  Widget build(BuildContext context) {
    final muted = CarrColors.muted(context);
    final line = CarrColors.line(context);
    final status = (ride['status'] ?? '').toString();
    final fare = ((ride['final_fare'] ?? 0) as num).toDouble() > 0
        ? ((ride['final_fare']) as num).toDouble()
        : ((ride['estimated_fare'] ?? 0) as num).toDouble();
    final pickupTitle =
        (ride['pickup_title'] ?? ride['pickup_location'] ?? '').toString();
    final dropTitle =
        (ride['drop_title'] ?? ride['drop_location'] ?? '').toString();
    final pickup = (ride['pickup_location'] ?? '').toString();
    final drop = (ride['drop_location'] ?? '').toString();
    final distance = (ride['distance_km'] as num?)?.toDouble();
    final duration = (ride['duration_minutes'] as num?)?.toInt();

    const danger = CarrColors.danger;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status + fare row
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor(context, status).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    status.replaceAll('_', ' ').toUpperCase(),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                      color: statusColor(context, status),
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  '₹${fare.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Pickup
            Row(
              children: [
                const Icon(Icons.trip_origin_rounded,
                    size: 15, color: CarrColors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Pickup',
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: CarrColors.mutedLight)),
                      Text(
                        pickupTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: CarrColors.ink(context)),
                      ),
                      Text(
                        pickup,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Container(width: 2, height: 12, color: line),
            ),
            // Drop
            Row(
              children: [
                const Icon(Icons.location_on_rounded, size: 15, color: danger),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Drop',
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: CarrColors.mutedLight)),
                      Text(
                        dropTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: CarrColors.ink(context)),
                      ),
                      Text(
                        drop,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Info chips: distance, duration, payment
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (distance != null)
                  _chip(
                      Icons.route_rounded, '${distance.toStringAsFixed(1)} km'),
                if (duration != null)
                  _chip(Icons.schedule_rounded, '$duration min'),
                _chip(
                    Icons.payments_outlined,
                    ((ride['payment_method'] ?? 'cash') as String)
                        .toUpperCase()),
              ],
            ),

            const SizedBox(height: 10),
            Divider(height: 1, color: CarrColors.line(context)),
            const SizedBox(height: 10),
            // Footer: details + rating
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () => context.push('/history/ride', extra: ride),
                  icon: const Icon(Icons.receipt_long_outlined, size: 16),
                  label: const Text('View details'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    foregroundColor: CarrColors.ink(context),
                    side: BorderSide(color: line),
                  ),
                ),
                const Spacer(),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(5, (i) {
                    final raw = ride['driver_rating_given'];
                    final filled = raw is num && i < raw.toInt();
                    return Icon(
                      Icons.star,
                      size: 18,
                      color: filled ? CarrColors.warning : Colors.grey.shade400,
                    );
                  }),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String text) {
    return Builder(
      builder: (context) {
        final muted = CarrColors.muted(context);
        final line = CarrColors.line(context);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: muted),
              const SizedBox(width: 4),
              Text(text,
                  style: TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w600, color: muted)),
            ],
          ),
        );
      },
    );
  }
}
