import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

class ChecklistRecordsPage extends StatefulWidget {
  const ChecklistRecordsPage({super.key});

  @override
  State<ChecklistRecordsPage> createState() => _ChecklistRecordsPageState();
}

class _ChecklistRecordsPageState extends State<ChecklistRecordsPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  final List<String> timeSlots = [
    '9-10 AM',
    '10-11 AM',
    '11 AM-12 PM',
    '12-1 PM',
    '1-2 PM',
    '2-3 PM',
    '3-4 PM',
    'Outside 9 AM-4 PM',
  ];

  DateTime? _selectedDate = DateTime.now();
  String? _selectedArea;

  List<String> _availableAreas = [];
  bool _loadingAreas = true;
  String? _areaError;

  @override
  void initState() {
    super.initState();
    _fetchAvailableAreas();
  }

  Future<void> _fetchAvailableAreas() async {
    try {
      final snapshot = await _firestore.collection('areas').get();

      final areas = snapshot.docs
          .map((doc) => doc.data()['name'])
          .whereType<String>()
          .map((area) => area.trim())
          .where((area) => area.isNotEmpty)
          .toSet()
          .toList()
        ..sort();

      if (!mounted) return;

      setState(() {
        _availableAreas = areas;
        _selectedArea = areas.isNotEmpty ? areas.first : null;
        _loadingAreas = false;
        _areaError = null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loadingAreas = false;
        _areaError = e.toString();
      });
    }
  }

  DateTime? _getTimestamp(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  List<Map<String, dynamic>> _getSafeStates(dynamic rawStates) {
    if (rawStates is! List) return [];

    return rawStates
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Map<String, int>? _getTimeSlotHours(String slot) {
    switch (slot) {
      case '9-10 AM':
        return {'start': 9, 'end': 10};
      case '10-11 AM':
        return {'start': 10, 'end': 11};
      case '11 AM-12 PM':
        return {'start': 11, 'end': 12};
      case '12-1 PM':
        return {'start': 12, 'end': 13};
      case '1-2 PM':
        return {'start': 13, 'end': 14};
      case '2-3 PM':
        return {'start': 14, 'end': 15};
      case '3-4 PM':
        return {'start': 15, 'end': 16};
      default:
        return null;
    }
  }

  bool _matchesTimeSlot(DateTime time, String slot) {
    final range = _getTimeSlotHours(slot);

    if (range == null) {
      return time.hour < 9 || time.hour >= 16;
    }

    return time.hour >= range['start']! && time.hour < range['end']!;
  }

  Map<String, dynamic> _getMostRecentStateData(
    dynamic rawStates,
    DateTime selectedDate,
    String slot,
  ) {
    final matchingStates = <Map<String, dynamic>>[];

    for (final item in _getSafeStates(rawStates)) {
      final date = _getTimestamp(item['timestamp']);
      if (date == null) continue;

      final sameDate = date.year == selectedDate.year &&
          date.month == selectedDate.month &&
          date.day == selectedDate.day;

      if (sameDate && _matchesTimeSlot(date, slot)) {
        matchingStates.add(item);
      }
    }

    matchingStates.sort((a, b) {
      return _getTimestamp(b['timestamp'])!
          .compareTo(_getTimestamp(a['timestamp'])!);
    });

    if (matchingStates.isEmpty) {
      return {
        'state': 'notClean',
        'latest': null,
        'completion': null,
      };
    }

    final latest = matchingStates.first;

    Map<String, dynamic>? completion;

    for (final item in matchingStates) {
      if (item['state'] == 'clean') {
        completion = item;
        break;
      }
    }

    return {
      'state': latest['state'] is String ? latest['state'] : 'notClean',
      'latest': latest,
      'completion': completion,
    };
  }

  Color _getStateColor(String state) {
    switch (state) {
      case 'clean':
        return Colors.green;
      case 'inProgress':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  String _getStateLabel(String state) {
    switch (state) {
      case 'clean':
        return 'Clean';
      case 'inProgress':
        return 'In Progress';
      default:
        return 'Not Clean';
    }
  }

  String _formatTimestamp(dynamic value) {
    final date = _getTimestamp(value);

    if (date == null) return 'Not available';

    return DateFormat('dd MMM yyyy, hh:mm a').format(date);
  }

  Future<void> _showRecordDetails(
    Map<String, dynamic> stateData,
    String checklistName,
  ) async {
    final latest = stateData['latest'] as Map<String, dynamic>?;
    final completion = stateData['completion'] as Map<String, dynamic>?;

    if (latest == null && completion == null) return;

    final evidence = completion ?? latest!;

    final imageUrl =
        evidence['imageUrl'] is String ? evidence['imageUrl'] as String : null;

    final latitude = evidence['latitude'];
    final longitude = evidence['longitude'];
    final accuracy = evidence['locationAccuracy'];
    final workerId = evidence['userID'];

    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(checklistName),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Latest status: ${_getStateLabel(stateData['state'] as String)}',
                  style: TextStyle(
                    color: _getStateColor(stateData['state'] as String),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Completion Evidence',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                if (imageUrl != null && imageUrl.isNotEmpty)
                  Image.network(
                    imageUrl,
                    height: 190,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return const Text('Unable to load photo.');
                    },
                  )
                else
                  const Text('No completion photo available.'),
                const SizedBox(height: 12),
                Text(
                  'Completion time: ${_formatTimestamp(evidence['timestamp'])}',
                ),
                const SizedBox(height: 6),
                Text('Worker ID: ${workerId ?? 'Not available'}'),
                const SizedBox(height: 6),
                Text('Latitude: ${latitude ?? 'Not available'}'),
                const SizedBox(height: 6),
                Text('Longitude: ${longitude ?? 'Not available'}'),
                const SizedBox(height: 6),
                Text(
                  'Location accuracy: ${accuracy != null ? '$accuracy m' : 'Not available'}',
                ),
                if (latest != null) ...[
                  const Divider(height: 24),
                  Text(
                    'Last status update: ${_formatTimestamp(latest['timestamp'])}',
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Checklist Records'),
        backgroundColor: Colors.orange.shade700,
        centerTitle: true,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                ElevatedButton(
                  onPressed: () async {
                    final pickedDate = await showDatePicker(
                      context: context,
                      initialDate: _selectedDate ?? DateTime.now(),
                      firstDate: DateTime(2023),
                      lastDate: DateTime.now().add(
                        const Duration(days: 365),
                      ),
                    );

                    if (pickedDate != null && mounted) {
                      setState(() => _selectedDate = pickedDate);
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.orange.shade700,
                  ),
                  child: Text(
                    _selectedDate == null
                        ? 'Select Date'
                        : DateFormat('MMM d, yyyy').format(_selectedDate!),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _loadingAreas
                      ? const Center(child: CircularProgressIndicator())
                      : DropdownButtonFormField<String>(
                          initialValue: _selectedArea,
                          isExpanded: true,
                          decoration: InputDecoration(
                            fillColor: Colors.white,
                            filled: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 0,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          hint: const Text('Select Area'),
                          items: _availableAreas.map((area) {
                            return DropdownMenuItem<String>(
                              value: area,
                              child: Text(
                                area,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: (value) {
                            setState(() => _selectedArea = value);
                          },
                        ),
                ),
              ],
            ),
          ),
          if (_areaError != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Unable to load areas: $_areaError',
                style: const TextStyle(color: Colors.red),
              ),
            ),
          Expanded(
            child: _selectedArea == null
                ? const Center(child: Text('No areas available'))
                : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: _firestore
                        .collection('checklists')
                        .where('area', isEqualTo: _selectedArea)
                        .snapshots(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting &&
                          !snapshot.hasData) {
                        return const Center(
                          child: CircularProgressIndicator(),
                        );
                      }

                      if (snapshot.hasError) {
                        return Center(
                          child: Text(
                            'Error loading records: ${snapshot.error}',
                          ),
                        );
                      }

                      final docs = snapshot.data?.docs ?? [];

                      if (docs.isEmpty) {
                        return const Center(
                          child: Text('No records found for this area.'),
                        );
                      }

                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SingleChildScrollView(
                          child: DataTable(
                            columnSpacing: 20,
                            headingRowColor: WidgetStateColor.resolveWith(
                              (states) => Colors.orange.shade100,
                            ),
                            columns: [
                              const DataColumn(
                                label: Text(
                                  'Time Slot',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              ...docs.map((doc) {
                                final name = doc.data()['name'];

                                return DataColumn(
                                  label: Text(
                                    name is String && name.isNotEmpty
                                        ? name
                                        : 'Unnamed Checklist',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                );
                              }),
                            ],
                            rows: timeSlots.map((slot) {
                              return DataRow(
                                cells: [
                                  DataCell(
                                    SizedBox(
                                      width: 125,
                                      child: Text(slot),
                                    ),
                                  ),
                                  ...docs.map((doc) {
                                    final data = doc.data();

                                    final name = data['name'] is String
                                        ? data['name'] as String
                                        : 'Unnamed Checklist';

                                    final stateData = _getMostRecentStateData(
                                      data['states'],
                                      _selectedDate ?? DateTime.now(),
                                      slot,
                                    );

                                    final state = stateData['state'] as String;

                                    final completion = stateData['completion'];

                                    final hasEvidence =
                                        stateData['latest'] != null;

                                    return DataCell(
                                      InkWell(
                                        onTap: hasEvidence
                                            ? () => _showRecordDetails(
                                                  stateData,
                                                  name,
                                                )
                                            : null,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 7,
                                          ),
                                          decoration: BoxDecoration(
                                            color: _getStateColor(state)
                                                .withAlpha(35),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                _getStateLabel(state),
                                                style: TextStyle(
                                                  color: _getStateColor(state),
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              if (completion != null) ...[
                                                const SizedBox(width: 5),
                                                Icon(
                                                  Icons.image,
                                                  size: 16,
                                                  color: _getStateColor(state),
                                                ),
                                              ],
                                              if (hasEvidence) ...[
                                                const SizedBox(width: 4),
                                                const Icon(
                                                  Icons.info_outline,
                                                  size: 15,
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
