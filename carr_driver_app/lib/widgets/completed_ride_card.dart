import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';

class CompletedRideCard extends StatelessWidget {
  final Map<String, dynamic> ride;
  const CompletedRideCard({super.key, required this.ride});

  Color _statusColor(BuildContext context, String status) {
    switch (status) {
      case 'completed':
        return CarrColors.success;
      case 'cancelled':
        return CarrColors.danger;
      case 'pending':
        return CarrColors.warning;
      default:
        return CarrColors.brand(context);
    }
  }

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
    final payment =
        ((ride['payment_method'] ?? 'cash') as String).toUpperCase();

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _statusColor(context, status).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  status.replaceAll('_', ' ').toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.4,
                    color: _statusColor(context, status),
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '₹${fare.toStringAsFixed(0)}',
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _leg(context, Icons.trip_origin_rounded, CarrColors.primary, 'Pickup',
              pickupTitle, pickup, muted),
          Padding(
            padding: const EdgeInsets.only(left: 7),
            child: Container(width: 2, height: 12, color: line),
          ),
          _leg(context, Icons.location_on_rounded, CarrColors.danger, 'Drop',
              dropTitle, drop, muted),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (distance != null)
                _chip(context, Icons.route_rounded,
                    '${distance.toStringAsFixed(1)} km'),
              if (duration != null)
                _chip(context, Icons.schedule_rounded, '$duration min'),
              _chip(context, Icons.payments_outlined, payment),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: line),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.push('/ride-details', extra: ride),
                  icon: const Icon(Icons.receipt_long_outlined, size: 16),
                  label: const Text('View details'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: CarrColors.ink(context),
                    side: BorderSide(color: line),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(5, (i) {
                  final raw = ride['driver_rating'];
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
    );
  }

  Widget _leg(BuildContext context, IconData icon, Color color, String label,
      String title, String address, Color muted) {
    return Row(
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 10, fontWeight: FontWeight.w600, color: muted)),
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800)),
              if (address != title)
                Text(address,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: muted)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _chip(BuildContext context, IconData icon, String text) {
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
  }
}
