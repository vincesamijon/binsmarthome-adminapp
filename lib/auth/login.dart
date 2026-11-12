import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const adminUserId = '53e9fce6-1927-4044-86b1-7a153bb6006c';

bool hasAdminAccess(String? userId) => userId == adminUserId;

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.authClient,
    required this.onAuthenticated,
  });
  final SupabaseClient? authClient;
  final VoidCallback onAuthenticated;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final email = TextEditingController();
  final password = TextEditingController();
  late final AnimationController _entranceController;
  late final List<CurvedAnimation> _entranceAnimations;
  bool obscure = true;
  bool rememberMe = true;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    );
    _entranceAnimations = List.generate(12, (order) {
      final start = order * .055;
      return CurvedAnimation(
        parent: _entranceController,
        curve: Interval(start, start + .38, curve: Curves.easeOutBack),
      );
    });
    _entranceController.forward();
  }

  @override
  void dispose() {
    for (final animation in _entranceAnimations) {
      animation.dispose();
    }
    _entranceController.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  void submit() async {
    if (!email.text.contains('@') || password.text.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid email and 6+ character password.'),
        ),
      );
      return;
    }
    setState(() => loading = true);
    try {
      if (widget.authClient == null) {
        await Future<void>.delayed(const Duration(milliseconds: 350));
      } else {
        await widget.authClient!.auth.signInWithPassword(
          email: email.text.trim(),
          password: password.text,
        );
        if (!hasAdminAccess(widget.authClient!.auth.currentUser?.id)) {
          await widget.authClient!.auth.signOut();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'This account is not authorized for this system.',
                ),
              ),
            );
          }
          return;
        }
      }

      if (mounted) widget.onAuthenticated();
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to connect. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/admin_login_backdrop.png',
            fit: BoxFit.cover,
            alignment: Alignment.center,
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Color(0x72101F35),
                  Color(0x32101F35),
                  Color(0x1C101F35),
                ],
                stops: [0, .48, 1],
              ),
            ),
          ),
          Positioned(
            top: -150,
            right: 170,
            child: _liquidGlow(size: 390, color: const Color(0x557BD7FF)),
          ),
          Positioned(
            bottom: -190,
            right: -70,
            child: _liquidGlow(size: 440, color: const Color(0x3C55A8FF)),
          ),
          SafeArea(child: _form(context)),
        ],
      ),
    );
  }

  Widget _liquidGlow({required double size, required Color color}) {
    return IgnorePointer(
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: size * .16, sigmaY: size * .16),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
      ),
    );
  }

  Widget _form(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final narrow = width < 360;
        final wide = width >= 1000;
        final verticalInset = narrow ? 18.0 : 32.0;
        final padding = narrow
            ? const EdgeInsets.all(18)
            : const EdgeInsets.symmetric(horizontal: 32, vertical: 34);
        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: narrow
                ? 12
                : wide
                ? 40
                : 24,
            vertical: verticalInset,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - verticalInset * 2).clamp(
                0.0,
                double.infinity,
              ),
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide ? 1360 : 480),
                child: Container(
                  key: const ValueKey('login-composition'),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 660,
                                  ),
                                  child: _slideIn(_loginBrandPanel(), 11),
                                ),
                              ),
                            ),
                            const SizedBox(width: 36),
                            SizedBox(
                              width: 540,
                              child: _loginFormCard(
                                context,
                                padding: padding,
                                narrow: false,
                              ),
                            ),
                          ],
                        )
                      : Column(
                          children: [
                            _slideIn(_loginBrandPanel(compact: true), 11),
                            const SizedBox(height: 18),
                            _loginFormCard(
                              context,
                              padding: padding,
                              narrow: narrow,
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _loginFormCard(
    BuildContext context, {
    required EdgeInsets padding,
    required bool narrow,
  }) {
    final children = <Widget>[
      _secureAccessBadge(),
      const SizedBox(height: 18),
      Text.rich(
        TextSpan(
          children: [
            const TextSpan(text: 'Welcome '),
            TextSpan(
              text: 'back',
              style: TextStyle(
                color: const Color(0xFF73B8FF),
                shadows: [
                  Shadow(
                    color: const Color(0xFF168BFF).withValues(alpha: .65),
                    blurRadius: 14,
                  ),
                ],
              ),
            ),
          ],
        ),
        style: TextStyle(
          color: Colors.white,
          fontSize: narrow ? 29 : 34,
          fontWeight: FontWeight.w800,
          letterSpacing: -.8,
        ),
      ),
      const SizedBox(height: 4),
      const Text(
        'Sign in to your admin workspace.',
        style: TextStyle(color: Color(0xFFB7CBE5), fontSize: 14, height: 1.5),
      ),
      const SizedBox(height: 24),
      _TypingBounceField(
        animationKey: const ValueKey('email-typing-bounce'),
        childBuilder: (onTextChanged) => TextField(
          controller: email,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.email, AutofillHints.username],
          style: const TextStyle(color: Colors.white),
          cursorColor: const Color(0xFF77BFFF),
          decoration: _decoration('Work email', Icons.mail_outline),
          onChanged: (_) => onTextChanged(),
        ),
      ),
      const SizedBox(height: 14),
      _TypingBounceField(
        animationKey: const ValueKey('password-typing-bounce'),
        childBuilder: (onTextChanged) => TextField(
          controller: password,
          obscureText: obscure,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => loading ? null : submit(),
          autocorrect: false,
          enableSuggestions: false,
          autofillHints: const [AutofillHints.password],
          style: const TextStyle(color: Colors.white),
          cursorColor: const Color(0xFF77BFFF),
          decoration: _decoration('Password', Icons.lock_outline).copyWith(
            suffixIcon: IconButton(
              tooltip: obscure ? 'Show password' : 'Hide password',
              onPressed: () => setState(() => obscure = !obscure),
              color: const Color(0xFFBED4F1),
              icon: Icon(
                obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
            ),
          ),
          onChanged: (_) => onTextChanged(),
        ),
      ),
      const SizedBox(height: 20),
      _signInButton(),
      const SizedBox(height: 10),
      Row(
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: Checkbox(
              value: rememberMe,
              onChanged: (value) => setState(() => rememberMe = value ?? false),
              activeColor: const Color(0xFF168BFF),
              side: BorderSide(color: Colors.white.withValues(alpha: .55)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Remember me',
              style: TextStyle(color: Color(0xFFD1DEEE), fontSize: 12),
            ),
          ),
          TextButton(
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Password reset email sent.')),
            ),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF39ABFF),
              padding: EdgeInsets.zero,
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Forgot password?'),
          ),
        ],
      ),
      const SizedBox(height: 4),
      Divider(height: 18, color: Colors.white.withValues(alpha: .16)),
      const Row(
        children: [
          Icon(
            Icons.verified_user_outlined,
            size: 17,
            color: Color(0xFF65B5FF),
          ),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'Authorized administrator accounts only',
              style: TextStyle(
                color: Color(0xFFB7CBE5),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    ];

    return _slideIn(
      _glassLoginCard(
        context,
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: _stagger(children),
        ),
      ),
      0,
    );
  }

  Widget _loginBrandPanel({bool compact = false}) {
    if (compact) {
      return _compactLogoCard();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              key: const ValueKey('login-brand-banner'),
              width: double.infinity,
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 18 : 26,
                vertical: compact ? 18 : 20,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    const Color(0xD9142237).withValues(alpha: .82),
                    const Color(0xB90B1A2D).withValues(alpha: .78),
                    const Color(0xA9203858).withValues(alpha: .70),
                  ],
                ),
                border: Border.all(
                  color: const Color(0xFF4CAFFF).withValues(alpha: .76),
                  width: 1.3,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF4C9DFF).withValues(alpha: .22),
                    blurRadius: 30,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Image.asset(
                    'assets/images/bin_smart_home_logo.png',
                    key: const ValueKey('login-brand-emblem'),
                    semanticLabel: 'BinSmart Home emblem',
                    width: compact ? 72 : 112,
                    height: compact ? 72 : 112,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.high,
                  ),
                  SizedBox(width: compact ? 12 : 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text.rich(
                            TextSpan(
                              children: [
                                const TextSpan(text: 'BinSmart '),
                                TextSpan(
                                  text: 'Home',
                                  style: TextStyle(
                                    color: const Color(0xFF48B1FF),
                                    shadows: [
                                      Shadow(
                                        color: const Color(
                                          0xFF278BFF,
                                        ).withValues(alpha: .6),
                                        blurRadius: 12,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            maxLines: 1,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: compact ? 23 : 35,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1,
                            ),
                          ),
                        ),
                        SizedBox(height: compact ? 4 : 8),
                        Text(
                          'Bringing Smart Living Home',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: const Color(0xFFB7D4F4),
                            fontSize: compact ? 9 : 15,
                            letterSpacing: compact ? 1 : 3.5,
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
        SizedBox(height: compact ? 18 : 28),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _featureIcon(Icons.home_outlined, compact: compact, large: true),
            const SizedBox(width: 18),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(
                      text: 'Manage your store, products,\nand operations — ',
                    ),
                    TextSpan(
                      text: 'all in one place.',
                      style: TextStyle(
                        color: const Color(0xFF45B4FF),
                        fontWeight: FontWeight.w700,
                        shadows: [
                          Shadow(
                            color: const Color(
                              0xFF087CFF,
                            ).withValues(alpha: .6),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                style: TextStyle(
                  color: const Color(0xFFE0EAF7),
                  fontSize: compact ? 13 : 18,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 18 : 28),
        Row(
          children: [
            Expanded(
              child: _featureItem(
                Icons.inventory_2_outlined,
                'Track Products',
                'Keep your inventory\nup to date.',
                compact: compact,
              ),
            ),
            SizedBox(width: compact ? 8 : 18),
            Expanded(
              child: _featureItem(
                Icons.query_stats_rounded,
                'Monitor Sales',
                'See your performance\nat a glance.',
                compact: compact,
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 14 : 22),
        Row(
          children: [
            Expanded(
              child: _featureItem(
                Icons.group_outlined,
                'Manage Accounts',
                'Control access and\npermissions.',
                compact: compact,
              ),
            ),
            SizedBox(width: compact ? 8 : 18),
            Expanded(
              child: _featureItem(
                Icons.verified_user_outlined,
                'Secure & Reliable',
                'Your data, our priority.',
                compact: compact,
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 18 : 32),
        Container(
          padding: const EdgeInsets.only(left: 18),
          decoration: const BoxDecoration(
            border: Border(
              left: BorderSide(color: Color(0xFF14A8FF), width: 2),
            ),
          ),
          child: const Text(
            'BETTER APPLIANCES.\nA SMARTER TOMORROW.',
            style: TextStyle(
              color: Color(0xFF19A8FF),
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
              height: 1.6,
            ),
          ),
        ),
      ],
    );
  }

  Widget _compactLogoCard() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          key: const ValueKey('login-brand-banner'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color(0xD9142237).withValues(alpha: .84),
                const Color(0xB90B1A2D).withValues(alpha: .82),
                const Color(0xA9203858).withValues(alpha: .74),
              ],
            ),
            border: Border.all(
              color: const Color(0xFF4CAFFF).withValues(alpha: .76),
              width: 1.3,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF4C9DFF).withValues(alpha: .2),
                blurRadius: 24,
                offset: const Offset(0, 9),
              ),
            ],
          ),
          child: Row(
            children: [
              Image.asset(
                'assets/images/bin_smart_home_logo.png',
                key: const ValueKey('login-brand-emblem'),
                semanticLabel: 'BinSmart Home emblem',
                width: 56,
                height: 56,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(text: 'BinSmart '),
                            TextSpan(
                              text: 'Home',
                              style: TextStyle(
                                color: const Color(0xFF48B1FF),
                                shadows: [
                                  Shadow(
                                    color: const Color(
                                      0xFF278BFF,
                                    ).withValues(alpha: .6),
                                    blurRadius: 9,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -.7,
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'Bringing Smart Living Home',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Color(0xFFB7D4F4),
                        fontSize: 9,
                        letterSpacing: .9,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _featureIcon(
    IconData icon, {
    required bool compact,
    bool large = false,
  }) {
    final size = large ? (compact ? 48.0 : 58.0) : (compact ? 42.0 : 52.0);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF07182B).withValues(alpha: .72),
        borderRadius: BorderRadius.circular(large ? 15 : 13),
        border: Border.all(
          color: const Color(0xFF318FD2).withValues(alpha: .42),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF178EFF).withValues(alpha: .12),
            blurRadius: 14,
          ),
        ],
      ),
      child: Icon(
        icon,
        color: const Color(0xFF42B3FF),
        size: large ? (compact ? 30 : 36) : (compact ? 23 : 28),
      ),
    );
  }

  Widget _featureItem(
    IconData icon,
    String title,
    String detail, {
    required bool compact,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _featureIcon(icon, compact: compact),
        SizedBox(width: compact ? 8 : 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: const Color(0xFFE2EBF7),
                  fontSize: compact ? 10 : 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                detail,
                style: TextStyle(
                  color: const Color(0xFFB2C5DC),
                  fontSize: compact ? 9 : 11,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _stagger(List<Widget> children) {
    var order = 1;
    return children.map((child) {
      if (child is SizedBox) return child;
      return _slideIn(child, order++);
    }).toList();
  }

  Widget _slideIn(Widget child, int order) {
    return AnimatedBuilder(
      animation: _entranceAnimations[order],
      child: child,
      builder: (context, child) {
        final progress = _entranceAnimations[order].value;
        return Opacity(
          opacity: progress.clamp(0.0, 1.0),
          child: Transform.translate(
            key: ValueKey('login-entrance-$order'),
            offset: Offset(0, 26 * (1 - progress)),
            child: child,
          ),
        );
      },
    );
  }

  Widget _secureAccessBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF8FC5FF).withValues(alpha: .1),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: const Color(0xFF91C6FF).withValues(alpha: .42),
        ),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.verified_user_outlined,
            color: Color(0xFFD5E8FF),
            size: 15,
          ),
          SizedBox(width: 7),
          Text(
            'ADMINISTRATOR ACCESS',
            style: TextStyle(
              color: Color(0xFFE0EDFC),
              fontSize: 9,
              fontWeight: FontWeight.w800,
              letterSpacing: .6,
            ),
          ),
        ],
      ),
    );
  }

  Widget _signInButton() {
    return Container(
      key: const ValueKey('login-sign-in-button'),
      width: double.infinity,
      height: 58,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF49AEFF), Color(0xFF0759DE), Color(0xFF0738B7)],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF91D3FF), width: 1),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1784FF).withValues(alpha: .38),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: loading ? null : submit,
            child: Center(
              child: loading
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Sign in',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(width: 9),
                        Icon(
                          Icons.arrow_forward_rounded,
                          color: Colors.white,
                          size: 19,
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _glassLoginCard(
    BuildContext context, {
    required EdgeInsets padding,
    required Widget child,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          key: const ValueKey('login-glass-card'),
          decoration: BoxDecoration(
            color: const Color(0xE90A1422),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xD31A2A40), Color(0xC70D1929), Color(0xD016263B)],
              stops: [0, .56, 1],
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: const Color(0xFF8CCBFF).withValues(alpha: .72),
              width: 1.25,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF061B35).withValues(alpha: .25),
                blurRadius: 40,
                offset: const Offset(0, 20),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                top: -92,
                right: -45,
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 34, sigmaY: 34),
                  child: Container(
                    width: 210,
                    height: 170,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF74D9F8).withValues(alpha: .26),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -100,
                left: -68,
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 38, sigmaY: 38),
                  child: Container(
                    width: 230,
                    height: 170,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF6C9DFF).withValues(alpha: .2),
                    ),
                  ),
                ),
              ),
              Padding(padding: padding, child: child),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _decoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Color(0xFFAFC0D5), fontSize: 13),
      prefixIcon: Icon(icon, size: 20, color: const Color(0xFF63C3FF)),
      filled: true,
      fillColor: const Color(0xFF7193B7).withValues(alpha: .24),
      contentPadding: const EdgeInsets.symmetric(vertical: 19, horizontal: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: .48)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: Colors.white.withValues(alpha: .48)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFF70C9FF), width: 1.8),
      ),
    );
  }
}

class _TypingBounceField extends StatefulWidget {
  const _TypingBounceField({
    required this.animationKey,
    required this.childBuilder,
  });

  final Key animationKey;
  final Widget Function(VoidCallback onTextChanged) childBuilder;

  @override
  State<_TypingBounceField> createState() => _TypingBounceFieldState();
}

class _TypingBounceFieldState extends State<_TypingBounceField>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounceController;
  late final Animation<double> _offsetY;

  @override
  void initState() {
    super.initState();
    _bounceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      value: 1,
    );
    _offsetY = Tween<double>(
      begin: -6,
      end: 0,
    ).chain(CurveTween(curve: Curves.easeOutBack)).animate(_bounceController);
  }

  void _handleTextChange() => _bounceController.forward(from: 0);

  @override
  void dispose() {
    _bounceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _bounceController,
      child: widget.childBuilder(_handleTextChange),
      builder: (context, child) {
        final offsetY = _offsetY.value;
        final bounce = (offsetY.abs() / 6).clamp(0.0, 1.0);
        return Transform.translate(
          key: widget.animationKey,
          offset: Offset(0, offsetY),
          child: Transform.scale(
            scale: 1 + .012 * (1 - bounce),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF51B9FF).withValues(
                      alpha: .18 * (1 - bounce),
                    ),
                    blurRadius: 14 * (1 - bounce),
                  ),
                ],
              ),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
