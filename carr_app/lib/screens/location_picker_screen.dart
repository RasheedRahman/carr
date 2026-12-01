import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme.dart';
import '../models/place.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';

class LocationPickerScreen extends StatefulWidget {
  final String title;
  final Place? initial;

  const LocationPickerScreen({super.key, required this.title, this.initial});

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  final MapController _mapController = MapController();
  final TextEditingController _search = TextEditingController();
  Timer? _searchDebounce;
  Timer? _reverseDebounce;

  LatLng _center = const LatLng(12.9716, 77.5946);
  Place? _selected;
  List<Place> _results = [];
  bool _searching = false;
  bool _resolving = false;
  bool _mapReady = false;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) {
      final initial = widget.initial!;
      _center = LatLng(initial.lat, initial.lng);
      _selected = initial;
      _search.text = initial.title;
    } else {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _locate(silent: true));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _applyMapCenter());
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _reverseDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _applyMapCenter() {
    if (!_mapReady) return;
    _mapController.move(_center, 15);
  }

  void _moveTo(LatLng point) {
    setState(() => _center = point);
    if (_mapReady) _mapController.move(point, 15);
    _reverseDebounce?.cancel();
    _reverseDebounce =
        Timer(const Duration(milliseconds: 500), () => _reverse(point));
  }

  Future<void> _locate({bool silent = false}) async {
    setState(() => _resolving = true);
    final position = await LocationService.currentPosition();
    if (!mounted) return;
    if (position == null) {
      setState(() => _resolving = false);
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content:
                  Text('Location unavailable. Enable GPS or search manually.')),
        );
      }
      return;
    }
    final point = LatLng(position.latitude, position.longitude);
    _moveTo(point);
  }

  Future<void> _reverse(LatLng point) async {
    setState(() => _resolving = true);
    final result =
        await ApiService.reverseGeocode(point.latitude, point.longitude);
    if (!mounted || _center != point) return;
    setState(() {
      _resolving = false;
      final label = (result?['label'] ?? '').toString();
      final subtitle = (result?['subtitle'] ?? '').toString();
      _selected = Place(
        label: label.isNotEmpty ? label : 'Selected location',
        subtitle: subtitle.isNotEmpty
            ? subtitle
            : '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}',
        lat: point.latitude,
        lng: point.longitude,
      );
    });
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    final query = value.trim();
    if (query.length < 2) {
      setState(() {
        _results = [];
        _searching = false;
      });
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 450), () async {
      setState(() => _searching = true);
      final results = await ApiService.searchPlaces(query);
      if (!mounted || _search.text.trim() != query) return;
      setState(() {
        _searching = false;
        _results = results
            .map(
                (item) => Place.fromJson((item as Map).cast<String, dynamic>()))
            .toList();
      });
    });
  }

  void _selectResult(Place place) {
    FocusScope.of(context).unfocus();
    _search.text = place.title;
    setState(() {
      _results = [];
      _selected = place;
      _center = LatLng(place.lat, place.lng);
    });
    _mapController.move(_center, 15);
  }

  void _confirm() {
    final place = _selected ??
        Place(
          label: 'Selected location',
          subtitle:
              '${_center.latitude.toStringAsFixed(5)}, ${_center.longitude.toStringAsFixed(5)}',
          lat: _center.latitude,
          lng: _center.longitude,
        );
    Navigator.pop(context, place);
  }

  @override
  Widget build(BuildContext context) {
    final dark = CarrColors.isDark(context);
    final card = CarrColors.card(context);
    final muted = CarrColors.muted(context);
    final line = CarrColors.line(context);

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _center,
                initialZoom: 15,
                maxZoom: 19,
                onTap: (tapPosition, point) => _moveTo(point),
                onMapReady: () {
                  _mapReady = true;
                  _applyMapCenter();
                },
                onPositionChanged: (camera, hasGesture) {
                  if (!hasGesture) return;
                  setState(() {
                    _center = camera.center;
                    _selected = null;
                  });
                  _reverseDebounce?.cancel();
                  _reverseDebounce = Timer(
                    const Duration(milliseconds: 550),
                    () => _reverse(camera.center),
                  );
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.carr.app',
                  maxNativeZoom: 19,
                  maxZoom: 19,
                  tileBuilder: dark ? darkModeTileBuilder : null,
                ),
                const RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution('OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            top: 12,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Material(
                  elevation: 8,
                  borderRadius: BorderRadius.circular(16),
                  color: card,
                  child: TextField(
                    controller: _search,
                    onChanged: _onSearchChanged,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search area, street or landmark',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searching
                          ? const Padding(
                              padding: EdgeInsets.all(14),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : _search.text.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.close),
                                  onPressed: () {
                                    _search.clear();
                                    setState(() => _results = []);
                                  },
                                ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: CarrColors.accent),
                      ),
                    ),
                  ),
                ),
                if (_results.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Material(
                    elevation: 8,
                    borderRadius: BorderRadius.circular(16),
                    color: card,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 260),
                      child: ListView.separated(
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        itemCount: _results.length,
                        separatorBuilder: (_, __) =>
                            Divider(height: 1, color: line),
                        itemBuilder: (context, index) {
                          final place = _results[index];
                          return ListTile(
                            leading: const Icon(Icons.location_on_outlined),
                            title: Text(
                              place.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              place.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => _selectResult(place),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          IgnorePointer(
            child: Center(
              child: Transform.translate(
                offset: const Offset(0, -26),
                child: Icon(
                  Icons.location_pin,
                  size: 52,
                  color: dark ? CarrColors.brandDark : CarrColors.primary,
                  shadows: const [
                    Shadow(color: Colors.black38, blurRadius: 10)
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 172,
            child: FloatingActionButton.small(
              heroTag: 'locate',
              onPressed: _resolving ? null : () => _locate(),
              backgroundColor: card,
              foregroundColor:
                  dark ? CarrColors.brandDark : CarrColors.brandLight,
              child: _resolving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.my_location),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Material(
              elevation: 10,
              borderRadius: BorderRadius.circular(20),
              color: card,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _selected?.title ?? 'Move the map to choose a location',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _selected?.description ??
                          '${_center.latitude.toStringAsFixed(5)}, ${_center.longitude.toStringAsFixed(5)}',
                      style: TextStyle(fontSize: 12, color: muted),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _confirm,
                        child: Text('Use this ${widget.title.toLowerCase()}'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
