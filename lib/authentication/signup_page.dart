import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:soochi/authentication/login_page.dart';
import 'package:soochi/views/admin_home_page.dart';
import 'package:soochi/views/on_duty_page.dart';

class SignUpPage extends StatefulWidget {
  const SignUpPage({super.key});

  @override
  State<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _uidController = TextEditingController();

  final TextEditingController _nameController = TextEditingController();

  final FirebaseAuth _auth = FirebaseAuth.instance;

  final GoogleSignIn _googleSignIn = GoogleSignIn();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  bool _isLoading = false;

  @override
  void dispose() {
    _uidController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _saveRoleAndName(String role, String name) async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString('role', role);
    await prefs.setString('name', name);
  }

  Future<UserCredential?> _signInWithGoogleOnWeb() async {
    try {
      return await _auth.signInWithPopup(
        GoogleAuthProvider(),
      );
    } catch (error) {
      _showSnackBar('Google login failed: $error');
      return null;
    }
  }

  Future<UserCredential?> _signInWithGoogleOnMobile() async {
    try {
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();

      if (googleUser == null) return null;

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      return await _auth.signInWithCredential(credential);
    } catch (error) {
      _showSnackBar('Google login failed: $error');
      return null;
    }
  }

  Future<String?> _storeUserData(User firebaseUser) async {
    try {
      // Firebase UID is the Firestore document ID.
      final userRef = _firestore.collection('users').doc(firebaseUser.uid);

      final document = await userRef.get();

      // EXISTING USER
      if (document.exists) {
        final data = document.data()!;

        final String savedRole = data['role']?.toString().trim() ?? '';

        final String savedName =
            data['name']?.toString() ?? firebaseUser.displayName ?? '';

        // Only these roles are accepted.
        if (savedRole != 'Coordinator' && savedRole != 'Supervisor') {
          _showSnackBar(
            'Invalid role in Firestore. Contact the administrator.',
          );
          return null;
        }

        await _saveRoleAndName(savedRole, savedName);

        return savedRole;
      }

      // NEW USER
      if (!_formKey.currentState!.validate()) {
        return null;
      }

      final String enteredUID = _uidController.text.trim();

      final String enteredName = _nameController.text.trim();

      // New users are always created as Supervisors.
      await userRef.set({
        'googleAuthID': firebaseUser.uid,
        'uid': enteredUID,
        'name': enteredName,
        'role': 'Supervisor',
      });

      await _saveRoleAndName(
        'Supervisor',
        enteredName,
      );

      return 'Supervisor';
    } catch (error) {
      _showSnackBar(
        'Error storing user data: $error',
      );
      return null;
    }
  }

  void _showSnackBar(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
      ),
    );
  }

  Future<void> _signInWithGoogle() async {
    if (_isLoading) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final UserCredential? credential = kIsWeb
          ? await _signInWithGoogleOnWeb()
          : await _signInWithGoogleOnMobile();

      if (credential?.user == null) return;

      final firebaseUser = credential!.user!;

      // Read the user's actual Firestore role.
      final String? savedRole = await _storeUserData(firebaseUser);

      if (savedRole == null || !mounted) return;

      // Navigate using the saved Firestore role.
      final Widget destination = savedRole == 'Coordinator'
          ? const AdminHomePage()
          : const OnDutyPage();

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => destination,
        ),
      );
    } catch (error) {
      _showSnackBar('Login error: $error');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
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
            child: Container(
              margin: const EdgeInsets.symmetric(
                horizontal: 24,
              ),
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
              child: SingleChildScrollView(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/images/mmu.png',
                      height: 90,
                    ),
                    const SizedBox(height: 12),
                    Icon(
                      Icons.account_circle,
                      size: 60,
                      color: Colors.orange.shade800,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'Create an Account',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.orange.shade800,
                      ),
                    ),
                    Text(
                      'Sign up to continue',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          TextFormField(
                            controller: _uidController,
                            decoration: InputDecoration(
                              labelText: 'UID',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Please enter your UID';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _nameController,
                            decoration: InputDecoration(
                              labelText: 'Name',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Please enter your Name';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            initialValue: 'Supervisor',
                            readOnly: true,
                            decoration: InputDecoration(
                              labelText: 'Role',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          _isLoading
                              ? CircularProgressIndicator(
                                  color: Colors.orange.shade700,
                                )
                              : ElevatedButton.icon(
                                  onPressed: _signInWithGoogle,
                                  icon: Image.asset(
                                    'assets/images/google_icon.png',
                                    height: 24,
                                    width: 24,
                                  ),
                                  label: const Text(
                                    'Sign up with Google',
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.orange.shade700,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    minimumSize: const Size(
                                      double.infinity,
                                      48,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 15),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Already have an account? ',
                          style: TextStyle(
                            color: Colors.grey.shade600,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const LoginPage(),
                              ),
                            );
                          },
                          child: Text(
                            'Login',
                            style: TextStyle(
                              color: Colors.orange.shade800,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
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
