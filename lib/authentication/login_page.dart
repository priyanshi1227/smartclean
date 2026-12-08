import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:soochi/authentication/signup_page.dart';
import 'package:soochi/views/admin_home_page.dart';
import 'package:soochi/views/on_duty_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final TextEditingController _employeeIdController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn();

  bool _isLoading = false;
  bool _showPassword = false;

  // Converts Employee ID into an internal Firebase login email.
  String _getWorkerEmail(String employeeId) {
    return '${employeeId.trim().toLowerCase()}@workers.smartclean.app';
  }

  // Common function to check the user's Firestore role.
  Future<void> _openDashboard(User user) async {
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();

    if (!snapshot.exists) {
      await _auth.signOut();
      throw Exception('Your account is not registered. Contact the admin.');
    }

    final data = snapshot.data()!;
    final role = data['role']?.toString().trim().toLowerCase() ?? '';
    final name = data['name']?.toString() ?? '';
    final area = data['area']?.toString();

    final prefs = await SharedPreferences.getInstance();

    await prefs.setString('role', role);
    await prefs.setString('name', name);

    if (area != null && area.isNotEmpty) {
      await prefs.setString('area', area);
    }

    if (!mounted) return;

    if (role == 'coordinator') {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => AdminHomePage(),
        ),
      );
    } else if (role == 'supervisor') {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => OnDutyPage(),
        ),
      );
    } else {
      await _auth.signOut();
      throw Exception('Invalid account role. Contact the admin.');
    }
  }

  // Worker login using Employee ID and password.
  Future<void> _loginWorker() async {
    final employeeId = _employeeIdController.text.trim();
    final password = _passwordController.text;

    if (employeeId.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter Employee ID and password.'),
        ),
      );
      return;
    }

    if (!RegExp(r'^[a-zA-Z0-9._-]+$').hasMatch(employeeId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid Employee ID.'),
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: _getWorkerEmail(employeeId),
        password: password,
      );

      if (credential.user != null) {
        await _openDashboard(credential.user!);
      }
    } on FirebaseAuthException catch (e) {
      String message;

      if (e.code == 'user-not-found' ||
          e.code == 'wrong-password' ||
          e.code == 'invalid-credential') {
        message = 'Incorrect Employee ID or password.';
      } else if (e.code == 'invalid-email') {
        message = 'Invalid Employee ID.';
      } else if (e.code == 'too-many-requests') {
        message = 'Too many attempts. Please try again later.';
      } else {
        message = e.message ?? 'Login failed.';
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  // Coordinator/Admin Google login.
  Future<void> _loginAdminWithGoogle() async {
    setState(() => _isLoading = true);

    try {
      UserCredential credential;

      if (kIsWeb) {
        credential = await _auth.signInWithPopup(
          GoogleAuthProvider(),
        );
      } else {
        final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();

        if (googleUser == null) return;

        final googleAuth = await googleUser.authentication;

        final googleCredential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );

        credential = await _auth.signInWithCredential(
          googleCredential,
        );
      }

      if (credential.user != null) {
        await _openDashboard(credential.user!);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _employeeIdController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.orange.shade50,
              Colors.orange.shade100,
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 24),
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.orange.withValues(alpha: 0.1),
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/images/mmu.png',
                      height: 90,
                    ),
                    const SizedBox(height: 25),
                    Icon(
                      Icons.cleaning_services,
                      size: 64,
                      color: Colors.orange.shade800,
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'SmartClean',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: Colors.orange.shade800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Worker Login',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 28),
                    TextField(
                      controller: _employeeIdController,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'Employee ID',
                        hintText: 'Enter your Employee ID',
                        prefixIcon: const Icon(Icons.badge),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _passwordController,
                      obscureText: !_showPassword,
                      onSubmitted: (_) => _loginWorker(),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _showPassword
                                ? Icons.visibility_off
                                : Icons.visibility,
                          ),
                          onPressed: () {
                            setState(() {
                              _showPassword = !_showPassword;
                            });
                          },
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _loginWorker,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orange.shade700,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: _isLoading
                            ? const CircularProgressIndicator(
                                color: Colors.white,
                              )
                            : const Text(
                                'Login',
                                style: TextStyle(fontSize: 16),
                              ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 12),
                    const Text(
                      'Coordinator / Admin',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: _isLoading ? null : _loginAdminWithGoogle,
                        icon: Image.asset(
                          'assets/images/google_icon.png',
                          height: 22,
                          width: 22,
                        ),
                        label: const Text('Login with Google'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.orange.shade800,
                          side: BorderSide(
                            color: Colors.orange.shade700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () {
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SignUpPage(),
                          ),
                        );
                      },
                      child: const Text('Coordinator Sign Up'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
