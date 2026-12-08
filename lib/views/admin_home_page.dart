import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:soochi/authentication/login_page.dart';
import 'package:soochi/views/areas_page_admin.dart';
import 'package:soochi/views/profile_page.dart';
import 'package:soochi/views/records.dart';

class AdminHomePage extends StatefulWidget {
  const AdminHomePage({super.key});

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  int _selectedIndex = 0;

  bool isAdmin = false;
  bool isChecking = true;

  String? errorMessage;

  final List<Widget> _pages = [
    ChecklistRecordsPage(),
    AreasPage(),
    ProfilePage(),
  ];

  @override
  void initState() {
    super.initState();
    _figureOutAdmin();
  }

  Future<void> _figureOutAdmin() async {
    try {
      final currentUser = FirebaseAuth.instance.currentUser;

      if (currentUser == null) {
        if (!mounted) return;

        setState(() {
          isAdmin = false;
          isChecking = false;
          errorMessage = 'Please sign in first.';
        });
        return;
      }

      // Get the Firestore document using the Firebase UID.
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .get();

      if (!snapshot.exists) {
        if (!mounted) return;

        setState(() {
          isAdmin = false;
          isChecking = false;
          errorMessage = 'User record not found in Firestore.';
        });
        return;
      }

      final data = snapshot.data()!;

      // Read the role saved in Firestore.
      final String role = data['role']?.toString().trim().toLowerCase() ?? '';

      // Coordinator gets Admin Dashboard access.
      final bool authorizedAdmin = role == 'coordinator';

      if (!mounted) return;

      setState(() {
        isAdmin = authorizedAdmin;
        isChecking = false;

        if (!authorizedAdmin) {
          errorMessage = 'Your account role is: $role';
        }
      });

      debugPrint('Firebase UID: ${currentUser.uid}');
      debugPrint('Firestore role: $role');
      debugPrint('Admin access: $authorizedAdmin');
    } catch (error) {
      debugPrint('Admin verification error: $error');

      if (!mounted) return;

      setState(() {
        isAdmin = false;
        isChecking = false;
        errorMessage = 'Unable to verify admin access: $error';
      });
    }
  }

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  Future<void> _signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();

    await FirebaseAuth.instance.signOut();

    if (!mounted) return;

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        builder: (context) => const LoginPage(),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Show loading while checking Firestore.
    if (isChecking) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    // Show access denied if the role is not Coordinator.
    if (!isAdmin) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.error,
                  size: 50,
                  color: Colors.red,
                ),
                const SizedBox(height: 10),
                const Text(
                  'You are not an admin',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  errorMessage ?? 'Admin access denied.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _signOut,
                  child: const Text('Sign Out'),
                ),
                const SizedBox(height: 10),
                ElevatedButton(
                  onPressed: () {
                    setState(() {
                      isChecking = true;
                    });
                    _figureOutAdmin();
                  },
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Admin Dashboard.
    return Scaffold(
      backgroundColor: Colors.orange[50],
      body: IndexedStack(
        index: _selectedIndex,
        children: _pages,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        selectedItemColor: Colors.orange[700],
        unselectedItemColor: Colors.grey,
        backgroundColor: Colors.orange[50],
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.list_alt),
            label: 'Records',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard),
            label: 'Admin',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
