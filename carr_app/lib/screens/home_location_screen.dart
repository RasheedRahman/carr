import 'dart:async';
import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/place.dart';
import '../services/api_service.dart';
import '../services/home_location_store.dart';
import '../services/location_service.dart';
import 'location_picker_screen.dart';

class HomeLocationScreen extends StatefulWidget {
  const HomeLocationScreen({super.key});

  @override
  State<HomeLocationScreen> createState() => _HomeLocationScreenState();
}

class _HomeLocationScreenState extends State<HomeLocationScreen> {
  final TextEditingController _search = TextEditingController();
  Timer? _debounce;
  List<Place> _results = [];
  List<Place> _recents = [];
  bool _searching = false;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    _search.addListener(_onQuery);
    _loadRecents();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.removeListener(_onQuery);
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadRecents() async {
    final items = await HomeLocationStore.recents();
    if (mounted) setState(() => _recents = items);
  }

  void _onQuery() {
    _debounce?.cancel();
    final query = _search.text.trim();
    if (query.isEmpty) {
      setState(() => _results = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      setState(() => _searching = true);
      final items = await ApiService.searchPlaces(query);
      if (!mounted) return;
      setState(() {
        _results = items
            .map((e) => Place.fromJson((e as Map).cast<String, dynamic>()))
            .toList();
        _searching = false;
      });
    });
  }

  Future<void> _choose(Place place) async {
    await HomeLocationStore.save(place);
    if (!mounted) return;
    Navigator.pop(context, place);
  }

  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final position = await LocationService.currentPosition();
      if (position == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content:
                    Text('Could not get your location. Check GPS permission.')),
          );
        }
        return;
      }
      final data = await ApiService.reverseGeocode(
          position.latitude, position.longitude);
      if (data == null) return;
      final place = Place.fromJson(data);
      final resolved = place.title.isEmpty
          ? Place(
              label: 'Current location',
              subtitle: '',
              lat: position.latitude,
              lng: position.longitude)
          : place;
      await _choose(resolved);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _pickOnMap() async {
    final place = await Navigator.of(context, rootNavigator: true).push<Place>(
      MaterialPageRoute(
          builder: (_) => const LocationPickerScreen(title: 'Set location')),
    );
    if (place != null) await _choose(place);
  }

  @override
  Widget build(BuildContext context) {
    final muted = CarrColors.muted(context);
    final line = CarrColors.line(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Select location')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _search,
            decoration: InputDecoration(
              hintText: 'Search area, street or landmark',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: CarrColors.card(context),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: line),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: line),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_search.text.trim().isNotEmpty) ...[
            if (_searching)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              ..._results.map((place) =>
                  _PlaceTile(place: place, onTap: () => _choose(place))),
            if (!_searching && _results.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                    child: Text('No places found',
                        style: TextStyle(color: muted))),
              ),
          ] else ...[
            _ActionTile(
              icon: _locating ? Icons.hourglass_top : Icons.my_location,
              title: _locating
                  ? 'Finding your location...'
                  : 'Use current location',
              onTap: _locating ? null : _useCurrentLocation,
            ),
            _ActionTile(
              icon: Icons.map_outlined,
              title: 'Pick on map',
              onTap: _pickOnMap,
            ),
            if (_recents.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Recent',
                  style: TextStyle(
                      color: muted, fontWeight: FontWeight.w700, fontSize: 12)),
              const SizedBox(height: 6),
              ..._recents.map((place) => _PlaceTile(
                    place: place,
                    icon: Icons.history,
                    onTap: () => _choose(place),
                  )),
            ],
          ],
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.icon, required this.title, this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: onTap,
        leading: Icon(icon, color: CarrColors.brand(context)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        trailing: Icon(Icons.chevron_right, color: CarrColors.muted(context)),
      ),
    );
  }
}

class _PlaceTile extends StatelessWidget {
  const _PlaceTile(
      {required this.place,
      required this.onTap,
      this.icon = Icons.location_on_outlined});
  final Place place;
  final VoidCallback onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: onTap,
        leading: Icon(icon, color: CarrColors.brand(context)),
        title: Text(place.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: place.description.isNotEmpty
            ? Text(place.description,
                maxLines: 2, overflow: TextOverflow.ellipsis)
            : null,
      ),
    );
  }
}
