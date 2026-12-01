import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../core/theme.dart';

/// Bottom sheet shown when GPS or location permission is off at app entry.
/// Mirrors the Sopzy delivery rider location gate, with Carr branding.
Future<void> showLocationGateSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isDismissible: false,
    enableDrag: false,
    useRootNavigator: true,
    builder: (ctx) =>
        const PopScope(canPop: false, child: _LocationGateSheet()),
  );
}

class _LocationGateSheet extends StatelessWidget {
  const _LocationGateSheet();

  Widget _bubble(double size, double alpha) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: alpha),
        ),
      );

  Future<void> _turnOn(BuildContext context) async {
    try {
      final serviceOn = await Geolocator.isLocationServiceEnabled();
      var permission = await Geolocator.checkPermission();
      if (!serviceOn) {
        await Geolocator.openLocationSettings();
      } else if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.deniedForever) {
          await Geolocator.openAppSettings();
        }
      } else if (permission == LocationPermission.deniedForever) {
        await Geolocator.openAppSettings();
      }
    } catch (_) {}
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final dark = CarrColors.isDark(context);
    final bodyColor = dark ? CarrColors.cardDark : CarrColors.cardLight;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: Material(
        color: bodyColor,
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
                        colors: [CarrColors.primary, CarrColors.primaryHover],
                      ),
                    ),
                  ),
                ),
                Positioned(right: -30, top: -34, child: _bubble(120, 0.18)),
                Positioned(right: 50, bottom: -46, child: _bubble(90, 0.12)),
                Positioned(left: -24, bottom: -30, child: _bubble(70, 0.12)),
                SizedBox(
                  width: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.25),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.55),
                                  width: 1.2,
                                ),
                              ),
                              child: const Icon(
                                Icons.my_location_rounded,
                                color: CarrColors.brandDark,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 14),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Location is Off',
                                    style: TextStyle(
                                      color: CarrColors.brandLight,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'Turn on location so you can receive ride requests nearby.',
                                    style: TextStyle(
                                      color: Color(0xE6171717),
                                      fontSize: 12.5,
                                      height: 1.35,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        GestureDetector(
                          onTap: () => _turnOn(context),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            decoration: BoxDecoration(
                              color: CarrColors.brandLight,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x33000000),
                                  blurRadius: 10,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.near_me_rounded,
                                  color: CarrColors.brandDark,
                                  size: 18,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'TURN ON LOCATION',
                                  style: TextStyle(
                                    color: CarrColors.brandDark,
                                    fontSize: 13.5,
                                    letterSpacing: 0.4,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            SafeArea(
              top: false,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(
                  foregroundColor: CarrColors.muted(context),
                  minimumSize: const Size.fromHeight(48),
                ),
                child: const Text(
                  'Later',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
