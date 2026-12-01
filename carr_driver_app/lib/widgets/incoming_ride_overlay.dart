import 'dart:async';

import 'package:flutter/material.dart';

import '../core/theme.dart';

class IncomingRideOverlay extends StatefulWidget {
  final Map<String, dynamic> ride;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  const IncomingRideOverlay({
    super.key,
    required this.ride,
    required this.onAccept,
    required this.onDecline,
  });

  static Future<void> show(
    BuildContext context, {
    required Map<String, dynamic> ride,
    required VoidCallback onAccept,
    required VoidCallback onDecline,
  }) {
    return showGeneralDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.72),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, _, __) => IncomingRideOverlay(
        ride: ride,
        onAccept: () {
          Navigator.of(dialogContext).pop();
          onAccept();
        },
        onDecline: () {
          Navigator.of(dialogContext).pop();
          onDecline();
        },
      ),
      transitionBuilder: (_, animation, __, child) {
        final curved =
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.92, end: 1).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  @override
  State<IncomingRideOverlay> createState() => _IncomingRideOverlayState();
}

class _IncomingRideOverlayState extends State<IncomingRideOverlay> {
  Timer? _ticker;
  int _secondsLeft = 0;

  @override
  void initState() {
    super.initState();
    _secondsLeft = _computeSeconds();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final next = _computeSeconds();
      setState(() => _secondsLeft = next);
      if (next <= 0) {
        _ticker?.cancel();
        widget.onDecline();
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  int _computeSeconds() {
    final raw = widget.ride['dispatch_expires_at']?.toString();
    final fallback = ((widget.ride['seconds_left'] as num?) ?? 0).toInt();
    if (raw == null || raw.isEmpty) return fallback;
    final hasZone = raw.endsWith('Z') || raw.contains('+');
    final expires = DateTime.tryParse(hasZone ? raw : '${raw}Z')?.toLocal();
    if (expires == null) return fallback;
    final seconds = expires.difference(DateTime.now()).inSeconds;
    return seconds < 0 ? 0 : seconds;
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final fare = ((ride['estimated_fare'] ?? 0) as num).toDouble();
    final customer = (ride['customer_name'] ?? 'Customer').toString();
    final pickup = _label(ride, 'pickup');
    final drop = _label(ride, 'drop');
    final pickupDistance = ride['pickup_distance_km'];
    final tripDistance = (ride['distance_km'] as num?)?.toDouble();
    final progress = _secondsLeft <= 0
        ? 0.0
        : (_secondsLeft.clamp(0, 60) / 60).clamp(0.0, 1.0);

    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 420),
              decoration: BoxDecoration(
                color: CarrColors.card(context),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: CarrColors.line(context)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 40,
                    offset: const Offset(0, 18),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                    decoration: const BoxDecoration(
                      color: CarrColors.primary,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(27),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: const BoxDecoration(
                            color: Colors.black,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.notifications_active_rounded,
                            color: CarrColors.primary,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'New ride request',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.black,
                                ),
                              ),
                              Text(
                                'Respond before the timer runs out',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _Countdown(seconds: _secondsLeft, progress: progress),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                customer,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w900,
                                  color: CarrColors.ink(context),
                                ),
                              ),
                            ),
                            Text(
                              '₹${fare.toStringAsFixed(0)}',
                              style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.8,
                                color: CarrColors.ink(context),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        _placeRow(
                          context,
                          icon: Icons.trip_origin_rounded,
                          color: CarrColors.primary,
                          label: 'Pickup',
                          title: pickup,
                        ),
                        Padding(
                          padding: const EdgeInsets.only(left: 7),
                          child: Container(
                            width: 2,
                            height: 16,
                            color: CarrColors.line(context),
                          ),
                        ),
                        _placeRow(
                          context,
                          icon: Icons.location_on_rounded,
                          color: CarrColors.danger,
                          label: 'Drop',
                          title: drop,
                        ),
                        if (pickupDistance is num ||
                            (tripDistance != null && tripDistance > 0)) ...[
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (pickupDistance is num)
                                _pill(
                                  context,
                                  Icons.near_me_rounded,
                                  '${pickupDistance.toDouble().toStringAsFixed(1)} km to pickup',
                                ),
                              if (tripDistance != null && tripDistance > 0)
                                _pill(
                                  context,
                                  Icons.route_rounded,
                                  '${tripDistance.toStringAsFixed(1)} km trip',
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 20),
                        SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: widget.onAccept,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: CarrColors.primary,
                              foregroundColor: Colors.black,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: const Text(
                              'Accept ride',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 48,
                          child: OutlinedButton(
                            onPressed: widget.onDecline,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: CarrColors.muted(context),
                              side: BorderSide(color: CarrColors.line(context)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: const Text(
                              'Decline',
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
          ),
        ),
      ),
    );
  }

  String _label(Map<String, dynamic> ride, String prefix) {
    final title = (ride['${prefix}_title'] ?? '').toString();
    final address = (ride['${prefix}_location'] ?? '').toString();
    if (title.isNotEmpty) return title;
    if (address.isNotEmpty) return address;
    return prefix == 'pickup' ? 'Pickup location' : 'Drop location';
  }

  Widget _placeRow(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String label,
    required String title,
  }) {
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
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: CarrColors.ink(context),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _pill(BuildContext context, IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: CarrColors.line(context).withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: CarrColors.muted(context)),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: CarrColors.muted(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _Countdown extends StatelessWidget {
  final int seconds;
  final double progress;

  const _Countdown({required this.seconds, required this.progress});

  @override
  Widget build(BuildContext context) {
    final urgent = seconds <= 10;
    return SizedBox(
      width: 56,
      height: 56,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 52,
            height: 52,
            child: CircularProgressIndicator(
              value: progress,
              strokeWidth: 4,
              backgroundColor: Colors.black.withValues(alpha: 0.18),
              valueColor: AlwaysStoppedAnimation<Color>(
                urgent ? CarrColors.danger : Colors.black,
              ),
            ),
          ),
          Text(
            '${seconds}s',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: urgent ? CarrColors.danger : Colors.black,
            ),
          ),
        ],
      ),
    );
  }
}
