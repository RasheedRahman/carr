import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../core/theme.dart';
import '../services/api_service.dart';
import '../presentation/blocs/auth/auth_cubit.dart';
import '../presentation/widgets/skeleton_wrapper.dart';

class AuthScreen extends StatefulWidget {
  final VoidCallback onLoggedIn;
  const AuthScreen({super.key, required this.onLoggedIn});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isRegister = false;
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _server = TextEditingController(text: ApiService.baseUrl);
  final _picker = ImagePicker();
  XFile? _avatar;
  Uint8List? _avatarBytes;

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
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    setState(() {
      _avatar = picked;
      _avatarBytes = bytes;
    });
  }

  Widget _avatarPicker() {
    final muted = CarrColors.muted(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Center(
        child: GestureDetector(
          onTap: _pickAvatar,
          child: Stack(
            children: [
              CircleAvatar(
                radius: 40,
                backgroundColor:
                    CarrColors.line(context).withValues(alpha: 0.35),
                backgroundImage:
                    _avatarBytes != null ? MemoryImage(_avatarBytes!) : null,
                child: _avatar != null
                    ? null
                    : Icon(Icons.person_outline, size: 36, color: muted),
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
                  padding: const EdgeInsets.all(6),
                  child: const Icon(Icons.camera_alt,
                      size: 13, color: Colors.black),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _submit(BuildContext context) {
    final auth = context.read<AuthCubit>();
    if (_isRegister) {
      auth.submitRegister(
        _name.text.trim(),
        _email.text.trim(),
        _phone.text.trim(),
        _password.text,
        profilePicture: _avatar == null
            ? null
            : ImagePayload(
                bytes: _avatarBytes ?? [],
                name: _avatar!.name,
                mimeType: _avatar!.mimeType,
              ),
      );
    } else {
      auth.submitLogin(_email.text.trim(), _password.text);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _server.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthCubit, AuthState>(
      listener: (context, state) {
        if (state is AuthLoggedIn) widget.onLoggedIn();
      },
      builder: (context, state) {
        final loading = state is AuthLoading;
        final error = state is AuthFailure ? state.message : null;

        return AuthShell(
          role: 'Rider',
          headline: 'Your ride,\nright on time.',
          tagline: 'Book, track and pay for rides in a few taps.',
          title: _isRegister ? 'Create your account' : 'Sign in',
          subtitle: _isRegister
              ? 'Book your first ride in minutes.'
              : 'Sign in to book and track rides.',
          child: SkeletonWrapper(
            loading: loading,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (error != null) AuthError(error),
                if (_isRegister) ...[
                  _avatarPicker(),
                  AuthField(
                    controller: _name,
                    label: 'Full name',
                    hint: 'John Doe',
                    icon: Icons.person_outline,
                    capitalization: TextCapitalization.words,
                  ),
                  AuthField(
                    controller: _phone,
                    label: 'Phone number',
                    hint: '+91 98765 43210',
                    icon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                  ),
                ],
                AuthField(
                  controller: _email,
                  label: 'Email address',
                  hint: 'you@example.com',
                  icon: Icons.mail_outline,
                  keyboardType: TextInputType.emailAddress,
                ),
                AuthField(
                  controller: _password,
                  label: 'Password',
                  hint: 'Enter your password',
                  icon: Icons.lock_outline,
                  password: true,
                ),
                const SizedBox(height: 4),
                AuthButton(
                  label: loading
                      ? 'Please wait...'
                      : (_isRegister ? 'Create Account' : 'Sign In'),
                  loading: loading,
                  onPressed: () => _submit(context),
                ),
                const SizedBox(height: 16),
                AuthSwitch(
                  prompt:
                      _isRegister ? 'Already have an account?' : 'New here?',
                  action: _isRegister ? 'Sign in' : 'Create an account',
                  onTap: () => setState(() => _isRegister = !_isRegister),
                ),
                const SizedBox(height: 8),
                _serverField(),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Lets the backend address be changed on the device. Android Studio's Run
  /// does not pass --dart-define, and `localhost` on a phone is the phone, so
  /// there has to be a way to point the app at this machine.
  Widget _serverField() {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: Material(
        type: MaterialType.transparency,
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 8),
          title: Text(
            'Server',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: CarrColors.muted(context),
            ),
          ),
          subtitle: Text(
            ApiService.baseUrl,
            style: TextStyle(fontSize: 11.5, color: CarrColors.muted(context)),
          ),
          children: [
            AuthField(
              controller: _server,
              label: 'Backend URL',
              hint: 'http://192.168.1.3:8000',
              icon: Icons.dns_outlined,
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 8),
            AuthButton(
              label: 'Use this server',
              onPressed: () async {
                await ApiService.setBaseUrl(_server.text);
                if (!mounted) return;
                setState(() {
                  _server.text = ApiService.baseUrl;
                });
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Using ${ApiService.baseUrl}')),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shared sign-in layout (same code lives in the rider and the driver app).
// ---------------------------------------------------------------------------

/// Shared sign-in layout (same for rider and driver).
/// Phone: gradient header on top, white rounded sheet filling the rest.
/// Wide screens (web / tablet): header + centred card.
class AuthShell extends StatelessWidget {
  /// Small tag next to the logo, e.g. "Rider" / "Driver".
  final String role;
  final String headline;
  final String tagline;
  final String title;
  final String subtitle;
  final Widget child;
  const AuthShell({
    super.key,
    required this.role,
    required this.headline,
    required this.tagline,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final dark = CarrColors.isDark(context);
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [CarrColors.primary, CarrColors.brandDark],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            Positioned(top: -70, right: -60, child: _circle(220, 0.07)),
            Positioned(top: 150, left: -90, child: _circle(180, 0.05)),
            SafeArea(
              bottom: false,
              child: LayoutBuilder(
                builder: (context, c) {
                  final wide = c.maxWidth >= 700;
                  final bottomInset = MediaQuery.of(context).padding.bottom;
                  if (wide) {
                    return SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: c.maxHeight),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _hero(context),
                                  _sheet(context, dark, true, 0),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: c.maxHeight),
                      child: IntrinsicHeight(
                        child: Column(
                          children: [
                            _hero(context),
                            Expanded(
                              child: _sheet(context, dark, false, bottomInset),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _circle(double size, double alpha) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: alpha),
        ),
      );

  Widget _hero(BuildContext context) {
    final dark = CarrColors.isDark(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 10, 14, 30),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF043D2E), Color(0xFF0B5D46)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
                child: const Icon(
                  Icons.local_taxi,
                  color: Colors.white,
                  size: 21,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Carr',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  role.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 10,
                    letterSpacing: 1,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Toggle theme',
                onPressed: () => ThemeController.toggle(context),
                icon: Icon(
                  dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ],
          ),
          const SizedBox(height: 26),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              headline,
              style: const TextStyle(
                fontSize: 30,
                height: 1.15,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(
              tagline,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.4,
                color: Colors.white.withValues(alpha: 0.78),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sheet(
    BuildContext context,
    bool dark,
    bool card,
    double bottomInset,
  ) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(24, 28, 24, 24 + bottomInset),
      decoration: BoxDecoration(
        color: CarrColors.card(context),
        borderRadius: card
            ? BorderRadius.circular(28)
            : const BorderRadius.vertical(top: Radius.circular(32)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.35 : 0.14),
            blurRadius: 30,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 13.5,
              color: CarrColors.muted(context),
            ),
          ),
          const SizedBox(height: 22),
          child,
        ],
      ),
    );
  }
}

/// Labelled, filled text field. Password fields get a show/hide eye.
class AuthField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final bool password;
  final TextInputType? keyboardType;
  final TextCapitalization capitalization;
  const AuthField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.password = false,
    this.keyboardType,
    this.capitalization = TextCapitalization.none,
  });

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final muted = CarrColors.muted(context);
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: w == 0 ? BorderSide.none : BorderSide(color: c, width: w),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: muted,
            ),
          ),
          const SizedBox(height: 7),
          TextField(
            controller: widget.controller,
            keyboardType: widget.keyboardType,
            textCapitalization: widget.capitalization,
            obscureText: widget.password && _hidden,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w400,
                color: muted.withValues(alpha: 0.7),
              ),
              filled: true,
              fillColor: CarrColors.line(context).withValues(alpha: 0.28),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 16),
              prefixIcon: Icon(widget.icon, size: 20, color: muted),
              suffixIcon: widget.password
                  ? IconButton(
                      splashRadius: 18,
                      onPressed: () => setState(() => _hidden = !_hidden),
                      icon: Icon(
                        _hidden
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 20,
                        color: muted,
                      ),
                    )
                  : null,
              border: border(Colors.transparent, 0),
              enabledBorder: border(Colors.transparent, 0),
              focusedBorder: border(CarrColors.brand(context), 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class AuthError extends StatelessWidget {
  final String message;
  const AuthError(this.message, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: CarrColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CarrColors.danger.withValues(alpha: 0.22)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 18, color: CarrColors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: CarrColors.danger,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Main button: same gradient as the header, white text.
class AuthButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback? onPressed;
  const AuthButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final disabled = loading || onPressed == null;
    return Opacity(
      opacity: disabled ? 0.8 : 1,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [CarrColors.primary, CarrColors.brandDark],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: CarrColors.brandDark.withValues(alpha: 0.35),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: disabled ? null : onPressed,
            child: SizedBox(
              width: double.infinity,
              height: 54,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (loading) ...[
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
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
}

/// "New here? Create an account" style line under the button.
class AuthSwitch extends StatelessWidget {
  final String prompt;
  final String action;
  final VoidCallback onTap;
  const AuthSwitch({
    super.key,
    required this.prompt,
    required this.action,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text.rich(
            TextSpan(
              text: '$prompt ',
              style: TextStyle(
                fontSize: 13.5,
                color: CarrColors.muted(context),
              ),
              children: [
                TextSpan(
                  text: action,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: CarrColors.brand(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
