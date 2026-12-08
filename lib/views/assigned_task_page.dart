import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:soochi/utils/cached_data.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:geolocator/geolocator.dart';

import '../dialogs/image_dialog.dart';

class AssignedTasksPage extends StatefulWidget {
  final DateTime selectedDate;

  const AssignedTasksPage({
    super.key,
    required this.selectedDate,
  });

  @override
  State<AssignedTasksPage> createState() => _AssignedTasksPageState();
}

class _AssignedTasksPageState extends State<AssignedTasksPage> {
  static const bool allowAnyTimeForTesting = true;

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String? currentUserID = FirebaseAuth.instance.currentUser?.uid;
  final ImagePicker _picker = ImagePicker();

  CloudinaryPublic? cloudinary;

  String? area;
  String? loadError;

  bool loading = true;
  bool isUploading = false;
  String? isUploadingID;

  String selectedTimeSlot = '';

  Timer? _stateTimer;

  List<Map<String, dynamic>> _checklistsCache = [];

  final List<String> timeSlots = [
    '9-10 AM',
    '10-11 AM',
    '11 AM-12 PM',
    '12-1 PM',
    '1-2 PM',
    '2-3 PM',
    '3-4 PM',
  ];

  @override
  void initState() {
    super.initState();
    _initializeCloudinary();
    _setupCurrentTimeSlot();
    _setupStateTimer();
    _initializeData();
  }

  void _initializeCloudinary() {
    try {
      final cloudName = dotenv.env['CLOUDINARY_CLOUD_NAME'];
      final uploadPreset = dotenv.env['CLOUDINARY_UPLOAD_PRESET'];

      if (cloudName == null ||
          cloudName.trim().isEmpty ||
          uploadPreset == null ||
          uploadPreset.trim().isEmpty) {
        debugPrint('Cloudinary configuration missing.');
        return;
      }

      cloudinary = CloudinaryPublic(
        cloudName,
        uploadPreset,
        cache: false,
      );

      debugPrint('Cloudinary initialized.');
    } catch (e) {
      debugPrint('Cloudinary initialization error: $e');
    }
  }

  @override
  void dispose() {
    _stateTimer?.cancel();
    super.dispose();
  }

  // --------------------------------------------------
  // INITIALIZE DATA
  // --------------------------------------------------

  Future<void> _initializeData() async {
    if (mounted) {
      setState(() {
        loading = true;
        loadError = null;
      });
    }

    try {
      await _setupArea();

      if (area != null && area!.trim().isNotEmpty) {
        await _fetchChecklists();
      } else {
        loadError = 'No area assigned to your Supervisor account.';
      }
    } catch (e, stackTrace) {
      debugPrint('Initialization error: $e');
      debugPrintStack(stackTrace: stackTrace);
      loadError = 'Unable to load your assigned area: $e';
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  // --------------------------------------------------
  // FETCH AREA
  // --------------------------------------------------

  Future<void> _setupArea() async {
    String? fetchedArea;

    if (currentUserID == null) {
      throw Exception('No Firebase user is logged in.');
    }

    final userDoc =
        await _firestore.collection('users').doc(currentUserID).get();

    if (userDoc.exists) {
      fetchedArea = userDoc.data()?['area']?.toString();
    }

    if (fetchedArea == null || fetchedArea.trim().isEmpty) {
      final snapshot = await _firestore
          .collection('users')
          .where('googleAuthID', isEqualTo: currentUserID)
          .limit(1)
          .get();

      if (snapshot.docs.isNotEmpty) {
        fetchedArea = snapshot.docs.first.data()['area']?.toString();
      }
    }

    if (fetchedArea == null || fetchedArea.trim().isEmpty) {
      try {
        final cachedData = await CachedData.getCachedNameRoleAndArea();
        final cachedArea = cachedData.$3;

        if (cachedArea != null && cachedArea.toString().trim().isNotEmpty) {
          fetchedArea = cachedArea.toString();
        }
      } catch (e) {
        debugPrint('Cache error: $e');
      }
    }

    if (fetchedArea != null && fetchedArea.trim().isNotEmpty) {
      fetchedArea = fetchedArea.trim();
      CachedData.setArea(fetchedArea);
    }

    if (mounted) {
      setState(() {
        area = fetchedArea;
      });
    }
  }

  // --------------------------------------------------
  // FETCH CHECKLISTS
  // --------------------------------------------------

  Future<void> _fetchChecklists() async {
    if (area == null || area!.trim().isEmpty) return;

    try {
      final snapshot = await _firestore
          .collection('checklists')
          .where('area', isEqualTo: area)
          .get();

      final newCache = snapshot.docs.map((doc) {
        return <String, dynamic>{
          'id': doc.id,
          ...doc.data(),
        };
      }).toList();

      if (!mounted) return;

      setState(() {
        _checklistsCache = newCache;
        loadError = null;
      });
    } catch (e, stackTrace) {
      debugPrint('Checklist error: $e');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        setState(() {
          loadError = 'Could not fetch checklists: $e';
        });
      }
    }
  }

  // --------------------------------------------------
  // TIME SLOTS
  // --------------------------------------------------

  void _setupStateTimer() {
    _stateTimer?.cancel();

    final now = DateTime.now();
    final nextHour = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour + 1,
    );

    _stateTimer = Timer(nextHour.difference(now), () {
      if (!mounted) return;

      _setupCurrentTimeSlot();
      _setupStateTimer();

      setState(() {});
    });
  }

  void _setupCurrentTimeSlot() {
    final hour = DateTime.now().hour;

    const slots = {
      9: '9-10 AM',
      10: '10-11 AM',
      11: '11 AM-12 PM',
      12: '12-1 PM',
      13: '1-2 PM',
      14: '2-3 PM',
      15: '3-4 PM',
    };

    if (mounted && slots.containsKey(hour)) {
      setState(() {
        selectedTimeSlot = slots[hour]!;
      });
    } else if (selectedTimeSlot.isEmpty && mounted) {
      setState(() {
        selectedTimeSlot = timeSlots[0];
      });
    }
  }

  bool _isCurrentTimeSlot(String timeSlot) {
    final now = DateTime.now();

    final todayDate = DateTime(now.year, now.month, now.day);
    final selectedDate = DateTime(
      widget.selectedDate.year,
      widget.selectedDate.month,
      widget.selectedDate.day,
    );

    if (todayDate != selectedDate) return false;

    const slots = {
      '9-10 AM': 9,
      '10-11 AM': 10,
      '11 AM-12 PM': 11,
      '12-1 PM': 12,
      '1-2 PM': 13,
      '2-3 PM': 14,
      '3-4 PM': 15,
    };

    return slots[timeSlot] == now.hour;
  }

  int _getStartHourFromTimeSlot(String timeSlot) {
    const slots = {
      '9-10 AM': 9,
      '10-11 AM': 10,
      '11 AM-12 PM': 11,
      '12-1 PM': 12,
      '1-2 PM': 13,
      '2-3 PM': 14,
      '3-4 PM': 15,
    };

    return slots[timeSlot] ?? 9;
  }

  // --------------------------------------------------
  // GPS
  // --------------------------------------------------

  Future<Position?> _getCurrentLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        throw Exception('Enable location services in Chrome.');
      }

      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw Exception(
          'Allow location access in Chrome site settings.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );

      debugPrint('GPS: ${position.latitude}, ${position.longitude}');

      return position;
    } catch (e) {
      debugPrint('GPS error: $e');

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Location error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }

      return null;
    }
  }

  // --------------------------------------------------
  // PHOTO PICKER
  // --------------------------------------------------

  Future<XFile?> _takePhoto() async {
    try {
      debugPrint('Opening photo picker...');

      // Chrome desktop uses gallery/file picker.
      // Mobile devices use the camera.
      final image = await _picker.pickImage(
        source: kIsWeb ? ImageSource.gallery : ImageSource.camera,
        imageQuality: 80,
      );

      if (image == null) {
        debugPrint('Photo selection cancelled.');

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No photo selected. Please try again.'),
            ),
          );
        }

        return null;
      }

      debugPrint('Selected photo: ${image.name}');
      return image;
    } catch (e, stackTrace) {
      debugPrint('Photo picker error: $e');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Unable to select photo: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }

      return null;
    }
  }

  // --------------------------------------------------
  // IMAGE COMPRESSION
  // --------------------------------------------------

  Future<dynamic> _compressImage(dynamic fileInput) async {
    try {
      if (kIsWeb && fileInput is XFile) {
        return await fileInput.readAsBytes();
      }

      if (fileInput is XFile) {
        final bytes = await fileInput.readAsBytes();

        return await FlutterImageCompress.compressWithList(
          bytes,
          quality: 60,
          minWidth: 1024,
          minHeight: 1024,
          format: CompressFormat.jpeg,
        );
      }

      if (fileInput is File) {
        final directory = await getTemporaryDirectory();

        final targetPath = path.join(
          directory.path,
          '${DateTime.now().millisecondsSinceEpoch}.jpg',
        );

        final result = await FlutterImageCompress.compressAndGetFile(
          fileInput.absolute.path,
          targetPath,
          quality: 70,
          minWidth: 1024,
          minHeight: 1024,
        );

        return result != null ? File(result.path) : null;
      }
    } catch (e) {
      debugPrint('Image compression error: $e');
    }

    return null;
  }

  // --------------------------------------------------
  // CLOUDINARY UPLOAD
  // --------------------------------------------------

  Future<String?> _uploadImageToCloudinary(XFile imageFile) async {
    if (cloudinary == null) {
      debugPrint('Cloudinary is not configured.');
      return null;
    }

    try {
      final compressedData = await _compressImage(imageFile);

      if (compressedData == null) return null;

      final identifier = 'image_${DateTime.now().millisecondsSinceEpoch}.jpg';

      late CloudinaryResponse response;

      if (imageFile is XFile && compressedData is Uint8List) {
        response = await cloudinary!.uploadFile(
          CloudinaryFile.fromBytesData(
            compressedData,
            identifier: identifier,
            resourceType: CloudinaryResourceType.Image,
            folder: 'soochi',
          ),
        );
      } else {
        debugPrint('Unsupported image data type.');
        return null;
      }

      debugPrint('Cloudinary URL: ${response.secureUrl}');
      return response.secureUrl;
    } catch (e, stackTrace) {
      debugPrint('Cloudinary upload error: $e');
      debugPrintStack(stackTrace: stackTrace);
      return null;
    }
  }

  // --------------------------------------------------
  // TASK STATE
  // --------------------------------------------------

  Future<void> _toggleState(
    String checklistId,
    String currentState,
  ) async {
    // A completed task is locked. It must not be changed back to Not Clean
    // by tapping the status badge again.
    if (currentState == 'clean') {
      debugPrint('TASK LOCKED: $checklistId is already completed.');
      return;
    }

    // Prevent double taps while a transition, photo selection, upload,
    // or Firestore write is in progress.
    if (isUploading) return;

    debugPrint('TASK TAP: id=$checklistId, currentState=$currentState');

    if (mounted) {
      setState(() {
        isUploading = true;
        isUploadingID = checklistId;
      });
    }

    try {
      String newState;
      String? imageUrl;
      Position? position;

      if (currentState == 'notClean') {
        // First tap marks the task as started.
        newState = 'inProgress';
      } else if (currentState == 'inProgress') {
        // Second tap requires photo evidence, GPS, and Cloudinary upload.
        debugPrint('COMPLETION STEP 1: opening photo picker');
        final imageFile = await _takePhoto();
        debugPrint('COMPLETION STEP 2: photo=${imageFile?.name}');

        if (imageFile == null) {
          debugPrint('Completion cancelled: no photo selected.');
          return;
        }

        debugPrint('COMPLETION STEP 3: requesting GPS');
        position = await _getCurrentLocation();
        debugPrint('COMPLETION STEP 4: GPS=$position');

        if (position == null) {
          debugPrint('Completion stopped: GPS location unavailable.');
          return;
        }

        if (cloudinary == null) {
          throw Exception(
            'Cloudinary is not configured. Check CLOUDINARY_CLOUD_NAME and CLOUDINARY_UPLOAD_PRESET in .env.',
          );
        }

        debugPrint('COMPLETION STEP 5: starting Cloudinary upload');
        imageUrl = await _uploadImageToCloudinary(imageFile);
        debugPrint('COMPLETION STEP 6: Cloudinary URL=$imageUrl');

        if (imageUrl == null || imageUrl.isEmpty) {
          throw Exception(
            'Cloudinary upload failed. Check the unsigned upload preset and browser console.',
          );
        }

        newState = 'clean';
      } else {
        // Unknown states should not silently reset a task.
        debugPrint('Unknown task state "$currentState" for $checklistId.');
        return;
      }

      final Map<String, dynamic> stateData = {
        'timestamp': Timestamp.now(),
        'state': newState,
        'userID': currentUserID,
      };

      if (newState == 'clean' && imageUrl != null && position != null) {
        stateData['imageUrl'] = imageUrl;
        stateData['latitude'] = position.latitude;
        stateData['longitude'] = position.longitude;
        stateData['locationAccuracy'] = position.accuracy;
      }

      debugPrint('FIRESTORE: saving state=$newState for $checklistId');
      await _firestore.collection('checklists').doc(checklistId).update({
        'states': FieldValue.arrayUnion([stateData]),
      });

      // Refresh while the task is still locked against additional taps.
      await _fetchChecklists();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              newState == 'clean'
                  ? 'Task completed. Photo and location saved.'
                  : 'Task marked In Progress.',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e, stackTrace) {
      debugPrint('TASK UPDATE ERROR: $e');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not update task: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 6),
          ),
        );
      }

      // Re-read the document in case the write succeeded but refresh failed.
      await _fetchChecklists();
    } finally {
      if (mounted) {
        setState(() {
          isUploading = false;
          isUploadingID = null;
        });
      }
    }
  }

  // --------------------------------------------------
  // GET STATE FOR SELECTED SLOT
  // --------------------------------------------------

  Map<String, dynamic>? _getLatestStateData(
    Map<String, dynamic> checklist,
  ) {
    final rawStates = checklist['states'];
    if (rawStates is! List) return null;

    late final DateTime rangeStart;
    late final DateTime rangeEnd;

    if (allowAnyTimeForTesting) {
      // In testing mode, include every state saved on the selected date.
      // This prevents updates made outside the normal 9 AM–4 PM slots
      // from being hidden by the one-hour slot filter.
      rangeStart = DateTime(
        widget.selectedDate.year,
        widget.selectedDate.month,
        widget.selectedDate.day,
      );
      rangeEnd = rangeStart.add(const Duration(days: 1));
    } else {
      final startHour = _getStartHourFromTimeSlot(selectedTimeSlot);
      rangeStart = DateTime(
        widget.selectedDate.year,
        widget.selectedDate.month,
        widget.selectedDate.day,
        startHour,
      );
      rangeEnd = rangeStart.add(const Duration(hours: 1));
    }

    Map<String, dynamic>? latestState;
    DateTime? latestDateTime;

    for (final entry in rawStates) {
      if (entry is! Map) continue;

      final timestamp = entry['timestamp'];
      if (timestamp is! Timestamp) continue;

      final dateTime = timestamp.toDate();
      if (dateTime.isBefore(rangeStart) || !dateTime.isBefore(rangeEnd)) {
        continue;
      }

      if (latestDateTime == null || dateTime.isAfter(latestDateTime)) {
        latestDateTime = dateTime;
        latestState = Map<String, dynamic>.from(entry);
      }
    }

    return latestState;
  }

  String _getCurrentState(Map<String, dynamic> checklist) {
    final state = _getLatestStateData(checklist)?['state'];

    return state is String ? state : 'notClean';
  }

  String? _getCurrentImageUrl(Map<String, dynamic> checklist) {
    final imageUrl = _getLatestStateData(checklist)?['imageUrl'];

    return imageUrl is String ? imageUrl : null;
  }

  // --------------------------------------------------
  // BUTTON ENABLEMENT
  // --------------------------------------------------

  bool _canToggleState() {
    if (allowAnyTimeForTesting) return true;

    final now = DateTime.now();

    final todayDate = DateTime(now.year, now.month, now.day);

    final selectedDate = DateTime(
      widget.selectedDate.year,
      widget.selectedDate.month,
      widget.selectedDate.day,
    );

    return todayDate == selectedDate && _isCurrentTimeSlot(selectedTimeSlot);
  }

  // --------------------------------------------------
  // COLORS
  // --------------------------------------------------

  Color _getStateColor(String state) {
    switch (state) {
      case 'clean':
        return Colors.green;
      case 'inProgress':
        return Colors.orange;
      case 'notClean':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  // --------------------------------------------------
  // CHECKLIST UI
  // --------------------------------------------------

  Widget _buildChecklistList() {
    if (_checklistsCache.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.assignment_outlined,
                size: 64,
                color: Colors.orange.shade300,
              ),
              const SizedBox(height: 16),
              Text(
                'No checklists assigned yet',
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.orange.shade800,
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Area: ${area ?? "Not assigned"}',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _fetchChecklists,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      itemCount: _checklistsCache.length,
      itemBuilder: (context, index) {
        final checklistData = _checklistsCache[index];

        final checklistId = checklistData['id'].toString();
        final currentState = _getCurrentState(checklistData);
        final imageUrl = _getCurrentImageUrl(checklistData);

        final canToggle = _canToggleState();

        final uploadingThisTask = isUploading && isUploadingID == checklistId;

        return Card(
          elevation: 2,
          margin: const EdgeInsets.only(bottom: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: Colors.orange.shade900,
              width: 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  Icons.list_alt,
                  color: Colors.orange.shade700,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        checklistData['name']?.toString() ??
                            'Unnamed Checklist',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Colors.orange.shade800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Area: ${checklistData['area'] ?? 'Unassigned'}',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.orange.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (imageUrl != null && imageUrl.isNotEmpty)
                  GestureDetector(
                    onTap: () => showImageDialog(context, imageUrl),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(
                        Icons.photo,
                        color: Colors.orange.shade700,
                      ),
                    ),
                  ),
                GestureDetector(
                  onTap: canToggle && !isUploading && currentState != 'clean'
                      ? () => _toggleState(checklistId, currentState)
                      : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: uploadingThisTask
                          ? Colors.grey
                          : canToggle
                              ? _getStateColor(currentState)
                              : _getStateColor(currentState).withOpacity(0.3),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _getStateColor(currentState),
                      ),
                    ),
                    child: uploadingThisTask
                        ? const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                height: 16,
                                width: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              ),
                              SizedBox(width: 8),
                              Text(
                                'Uploading...',
                                style: TextStyle(color: Colors.white),
                              ),
                            ],
                          )
                        : Text(
                            currentState == 'notClean'
                                ? 'Not Clean'
                                : currentState == 'inProgress'
                                    ? 'In Progress'
                                    : 'Completed',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // --------------------------------------------------
  // MAIN UI
  // --------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final dateFormatted = DateFormat('MMM d, yyyy').format(widget.selectedDate);

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Column(
          children: [
            const Text(
              'Tasks Assigned',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 22,
                color: Colors.white,
                letterSpacing: 2,
              ),
            ),
            Text(
              dateFormatted,
              style: TextStyle(
                fontSize: 14,
                color: Colors.white.withOpacity(0.9),
              ),
            ),
          ],
        ),
        backgroundColor: Colors.orange.shade700,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            bottom: Radius.circular(16),
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: timeSlots.map((slot) {
                  final isSelected = selectedTimeSlot == slot;

                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ElevatedButton(
                      onPressed: () {
                        setState(() {
                          selectedTimeSlot = slot;
                        });
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isSelected
                            ? Colors.orange.shade700
                            : Colors.orange.shade100,
                        foregroundColor:
                            isSelected ? Colors.white : Colors.orange.shade800,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                      ),
                      child: Text(
                        slot,
                        style: TextStyle(
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          if (loading)
            Expanded(
              child: Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(
                    Colors.orange.shade700,
                  ),
                ),
              ),
            )
          else if (area == null || area!.isEmpty)
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 64,
                        color: Colors.orange.shade300,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        loadError ?? 'No area assigned',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.orange.shade800,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _initializeData,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Try Again'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (loadError != null && _checklistsCache.isEmpty)
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        size: 56,
                        color: Colors.red,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        loadError!,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _fetchChecklists,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: RefreshIndicator(
                onRefresh: _fetchChecklists,
                color: Colors.orange.shade700,
                child: _buildChecklistList(),
              ),
            ),
        ],
      ),
    );
  }
}

extension DateTimeExtension on DateTime {
  bool isToday() {
    final now = DateTime.now();

    return year == now.year && month == now.month && day == now.day;
  }
}
