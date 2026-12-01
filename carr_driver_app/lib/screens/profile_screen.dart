import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../core/theme.dart';
import '../services/api_service.dart';

class DriverProfileScreen extends StatefulWidget {
  const DriverProfileScreen({super.key});

  @override
  State<DriverProfileScreen> createState() => _DriverProfileScreenState();
}

class _DriverProfileScreenState extends State<DriverProfileScreen> {
  final _picker = ImagePicker();
  bool _uploadingAvatar = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _pickAvatar() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: CarrColors.card(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: CarrColors.line(context),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.camera_alt_outlined),
            title: const Text('Camera'),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Gallery'),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
    if (source == null || !mounted) return;
    final picked = await _picker.pickImage(
      source: source,
      imageQuality: 85,
      maxWidth: 1024,
    );
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    setState(() => _uploadingAvatar = true);
    final upload = await DriverApiService.uploadImage(ImagePayload(
      bytes: bytes,
      name: picked.name,
      mimeType: picked.mimeType,
    ));
    final url = upload['url']?.toString();
    if (url == null) {
      if (!mounted) return;
      setState(() => _uploadingAvatar = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(upload['error']?.toString() ?? 'Upload failed')),
      );
      return;
    }
    final patch = await DriverApiService.updateProfilePicture(url);
    if (!mounted) return;
    setState(() => _uploadingAvatar = false);
    if (patch['error'] != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(patch['error'].toString())),
      );
      return;
    }
    await DriverApiService.loadDriverFromToken();
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    await DriverApiService.loadDriver();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final driver = DriverApiService.driver;
    final name = driver?['name']?.toString() ?? 'Driver';
    final email = driver?['email']?.toString() ?? '';
    final rating = (driver?['rating'] as num?)?.toDouble() ?? 5.0;
    final vehicleType = driver?['vehicle_type']?.toString() ?? '';
    final vehicleNumber = driver?['vehicle_number']?.toString() ?? '';
    final vehicle = [vehicleType, vehicleNumber]
        .where((part) => part.isNotEmpty)
        .join(' • ');
    final vehicleCategory =
        (driver?['vehicle_category']?.toString() ?? 'sedan').toUpperCase();
    final companyName = driver?['company_name']?.toString();
    final avatarUrl = driver?['profile_picture_url']?.toString();
    final online = driver?['is_available'] == true;
    final muted = CarrColors.muted(context);

    return Scaffold(
      appBar: AppBar(title: const Text('My Account')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            _headerCard(
              context,
              name: name,
              email: email,
              rating: rating,
              vehicle: vehicle,
              online: online,
              vehicleCategory: vehicleCategory,
              companyName: companyName,
              avatarUrl: avatarUrl,
            ),
            const SizedBox(height: 14),
            _menuCard(context),
            const SizedBox(height: 18),
            Center(
              child: Text(
                'Carr Driver • Comfortable at rides and rate',
                style: TextStyle(fontSize: 11, color: muted),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _headerCard(
    BuildContext context, {
    required String name,
    required String email,
    required double rating,
    required String vehicle,
    required bool online,
    required String vehicleCategory,
    String? companyName,
    String? avatarUrl,
  }) {
    final ink = CarrColors.ink(context);
    final muted = CarrColors.muted(context);
    final initials = name.trim().isNotEmpty
        ? name.trim().substring(0, 1).toUpperCase()
        : 'D';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: CarrColors.line(context)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: _uploadingAvatar ? null : _pickAvatar,
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: CarrColors.primary,
                      backgroundImage:
                          avatarUrl != null ? NetworkImage(avatarUrl) : null,
                      child: avatarUrl != null
                          ? null
                          : Text(
                              initials,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: CarrColors.brandLight,
                              ),
                            ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: CarrColors.primary,
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: CarrColors.card(context), width: 2),
                        ),
                        padding: const EdgeInsets.all(5),
                        child: _uploadingAvatar
                            ? const SizedBox(
                                width: 12,
                                height: 12,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.black),
                              )
                            : const Icon(Icons.camera_alt,
                                size: 12, color: Colors.black),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                    if (email.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: muted),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: CarrColors.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.star_rounded,
                        size: 15, color: CarrColors.warning),
                    const SizedBox(width: 4),
                    Text(
                      rating.toStringAsFixed(1),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, thickness: 1, color: CarrColors.line(context)),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _HeaderStat(
                  label: 'Vehicle',
                  value: vehicle.isEmpty ? 'Not set' : vehicle,
                ),
              ),
              Container(
                width: 1,
                height: 30,
                color: CarrColors.line(context),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _HeaderStat(
                  label: 'Status',
                  value: online ? 'Online' : 'Offline',
                  valueColor:
                      online ? CarrColors.online : CarrColors.muted(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, thickness: 1, color: CarrColors.line(context)),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _HeaderStat(
                  label: 'Category',
                  value: vehicleCategory,
                ),
              ),
              Container(
                width: 1,
                height: 30,
                color: CarrColors.line(context),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _HeaderStat(
                  label: 'Company',
                  value: companyName ?? 'Independent',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _menuCard(BuildContext context) {
    final dark = CarrColors.isDark(context);
    final rows = <Widget>[
      _MenuRow(
        icon: Icons.receipt_long_outlined,
        title: 'My Rides',
        subtitle: 'Trips and history',
        onTap: () => context.go('/rides'),
      ),
      _MenuRow(
        icon: Icons.payments_outlined,
        title: 'Earnings',
        subtitle: 'Completed rides and payouts',
        onTap: () => context.go('/earnings'),
      ),
      _MenuRow(
        icon: Icons.price_change_outlined,
        title: 'My Rates',
        subtitle: 'Local and city pricing',
        onTap: () => context.go('/rates'),
      ),
      _MenuRow(
        icon: dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
        title: 'Dark mode',
        subtitle: dark ? 'Dark theme is on' : 'Light theme is active',
        showArrow: false,
        trailing: Switch(
          value: dark,
          onChanged: (_) => ThemeController.toggle(context),
        ),
      ),
      _MenuRow(
        icon: Icons.logout_rounded,
        title: 'Logout',
        color: CarrColors.danger,
        showArrow: false,
        onTap: () async {
          await DriverApiService.logout();
          if (context.mounted) context.go('/auth');
        },
      ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: CarrColors.line(context)),
      ),
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            rows[i],
            if (i != rows.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                color: CarrColors.line(context),
              ),
          ],
        ],
      ),
    );
  }
}

class _HeaderStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  const _HeaderStat({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: valueColor ?? CarrColors.ink(context),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: CarrColors.muted(context)),
        ),
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool showArrow;
  final Color? color;
  const _MenuRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.showArrow = true,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? CarrColors.ink(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          children: [
            Icon(icon, size: 24, color: foreground),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: foreground,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 12,
                        color: CarrColors.muted(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null)
              trailing!
            else if (showArrow)
              Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: CarrColors.muted(context),
              ),
          ],
        ),
      ),
    );
  }
}
