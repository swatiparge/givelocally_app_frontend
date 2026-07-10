import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/auth_provider.dart';
import '../../services/navigation_service.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  Future<void> _checkStatus() async {
    // Add a small delay for branding/splash
    await Future.delayed(const Duration(seconds: 2));

    if (!mounted) return;

    // Use Riverpod to access AuthService
    final authService = ref.read(authServiceProvider);
    final String nextStep = await authService.getNextStep();

    if (!mounted) return;

    if (nextStep == '/home') {
      // Using GoRouter navigation
      context.goHome();
    } else if (nextStep == '/location-setup') {
      context.goLocationSetup();
    } else {
      context.goPhoneLogin();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Give Locally Logo
            Image.asset(
              'assets/app_icon.png',
              width: 250,
              fit: BoxFit.contain,
            ),
          ],
        ),
      ),
    );
  }
}
