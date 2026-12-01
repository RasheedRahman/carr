import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../core/theme.dart';
import '../presentation/blocs/profile/profile_cubit.dart';
import '../presentation/widgets/skeleton_wrapper.dart';
import '../services/api_service.dart';

class ProfileScreen extends StatefulWidget {
  final VoidCallback onLogout;
  const ProfileScreen({super.key, required this.onLogout});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _picker = ImagePicker();
  bool _uploadingAvatar = false;

  @override
  void initState() {
    super.initState();
    context.read<ProfileCubit>().load();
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
    final upload = await ApiService.uploadImage(ImagePayload(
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
    final patch = await ApiService.updateProfilePicture(url);
    if (!mounted) return;
    setState(() => _uploadingAvatar = false);
    if (patch['error'] != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(patch['error'].toString())),
      );
      return;
    }
    await context.read<ProfileCubit>().load();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileCubit, ProfileState>(
      builder: (context, state) {
        final loading = state is ProfileInitial || state is ProfileLoading;
        final customer = state is ProfileLoaded ? state.customer : null;
        final error = state is ProfileFailure ? state.message : null;
        final name = customer?.name ?? 'Customer';
        final email = customer?.email ?? 'email@example.com';
        final phone = customer?.phone ?? '';
        final rides = customer?.totalRides ?? 0;
        final spent = customer?.totalSpent ?? 0;
        final rating = customer?.rating ?? 5.0;
        final wallet = customer?.walletBalance ?? 0;
        final avatarUrl = customer?.profilePictureUrl;
        final muted = CarrColors.muted(context);

        return Scaffold(
          appBar: AppBar(title: const Text('My Account')),
          body: RefreshIndicator(
            onRefresh: () => context.read<ProfileCubit>().load(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
              children: [
                SkeletonWrapper(
                  loading: loading,
                  skeletonChild: _headerCard(
                      context, name, email, phone, rides, spent, rating, avatarUrl),
                  child: _headerCard(
                      context, name, email, phone, rides, spent, rating, avatarUrl),
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(Icons.error_outline_rounded,
                          color: CarrColors.danger, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          error,
                          style: const TextStyle(
                            color: CarrColors.danger,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => context.read<ProfileCubit>().load(),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                SkeletonWrapper(
                  loading: loading,
                  skeletonChild: _menuCard(context, wallet),
                  child: _menuCard(context, wallet),
                ),
                const SizedBox(height: 18),
                Center(
                  child: Text(
                    'Carr • Comfortable at rides and rate',
                    style: TextStyle(fontSize: 11, color: muted),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _headerCard(
    BuildContext context,
    String name,
    String email,
    String phone,
    int rides,
    double spent,
    double rating,
    String? avatarUrl,
  ) {
    final ink = CarrColors.ink(context);
    final muted = CarrColors.muted(context);
    final initials = name.trim().isNotEmpty
        ? name.trim().substring(0, 1).toUpperCase()
        : 'C';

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
                          border:
                              Border.all(color: CarrColors.card(context), width: 2),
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
                    const SizedBox(height: 2),
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: muted),
                    ),
                    if (phone.isNotEmpty)
                      Text(
                        phone,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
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
                child: _HeaderStat(label: 'Total rides', value: '$rides'),
              ),
              Container(
                width: 1,
                height: 30,
                color: CarrColors.line(context),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: _HeaderStat(
                  label: 'Total spent',
                  value: '₹${spent.toStringAsFixed(0)}',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _menuCard(BuildContext context, double wallet) {
    final dark = CarrColors.isDark(context);
    final rows = <Widget>[
      _MenuRow(
        icon: Icons.receipt_long_outlined,
        title: 'My Rides',
        subtitle: 'Past trips and receipts',
        onTap: () => context.go('/history'),
      ),
      _MenuRow(
        icon: Icons.account_balance_wallet_outlined,
        title: 'My Wallet',
        subtitle: '₹${wallet.toStringAsFixed(0)} available',
        onTap: () => context.go('/wallet'),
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
        onTap: () {
          context.read<ProfileCubit>().signOut();
          widget.onLogout();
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
  const _HeaderStat({
    required this.label,
    required this.value,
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
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: CarrColors.ink(context),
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
