import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:soochi/dialogs/image_dialog.dart';

class ChecklistOverviewPage extends StatefulWidget {
  final String area;

  const ChecklistOverviewPage({
    super.key,
    required this.area,
  });

  @override
  State<ChecklistOverviewPage> createState() => _ChecklistOverviewPageState();
}

class _ChecklistOverviewPageState extends State<ChecklistOverviewPage> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  DateTime? _getTimestamp(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }

  String _formatTimestamp(dynamic value) {
    final date = _getTimestamp(value);

    if (date == null) return 'Not available';

    return DateFormat('dd MMM yyyy, hh:mm a').format(date);
  }

  List<Map<String, dynamic>> _getSafeStates(dynamic rawStates) {
    if (rawStates is! List) return [];

    return rawStates
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Map<String, dynamic> _getLatestStateData(dynamic rawStates) {
    final states = _getSafeStates(rawStates);

    states.removeWhere(
      (item) => _getTimestamp(item['timestamp']) == null,
    );

    states.sort((a, b) {
      return _getTimestamp(b['timestamp'])!
          .compareTo(_getTimestamp(a['timestamp'])!);
    });

    if (states.isEmpty) {
      return {
        'state': 'notClean',
        'latest': null,
        'completion': null,
      };
    }

    final latest = states.first;

    Map<String, dynamic>? completion;

    for (final item in states) {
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

  Future<void> _addChecklist() async {
    final controller = TextEditingController();

    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Add Checklist'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Checklist name',
              hintText: 'Enter checklist name',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext, controller.text.trim());
              },
              child: const Text('Add'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (name == null || name.trim().isEmpty) return;

    try {
      await _firestore.collection('checklists').add({
        'name': name.trim(),
        'area': widget.area,
        'states': <Map<String, dynamic>>[],
        'latitude': null,
        'longitude': null,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to add checklist: $e')),
      );
    }
  }

  Future<void> _deleteChecklist(
    String checklistId,
    String checklistName,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Checklist'),
          content: Text(
            'Are you sure you want to delete "$checklistName"? '
            'Its completion records will also be deleted.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text(
                'Delete',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      await _firestore.collection('checklists').doc(checklistId).delete();
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to delete checklist: $e')),
      );
    }
  }

  Widget _buildDetailRow(
    IconData icon,
    String label,
    String value,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.grey.shade700),
          const SizedBox(width: 8),
          Expanded(
            child: Text('$label: $value'),
          ),
        ],
      ),
    );
  }

  Widget _buildCompletionEvidence(
    BuildContext context,
    Map<String, dynamic>? completion,
  ) {
    if (completion == null) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Text('No completed record is available yet.'),
      );
    }

    final imageUrl = completion['imageUrl'] is String
        ? completion['imageUrl'] as String
        : null;

    final latitude = completion['latitude'];
    final longitude = completion['longitude'];
    final accuracy = completion['locationAccuracy'];
    final workerId = completion['userID'];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          const Text(
            'Most Recent Completion Evidence',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 10),
          if (imageUrl != null && imageUrl.isNotEmpty)
            GestureDetector(
              onTap: () => showImageDialog(context, imageUrl),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.network(
                  imageUrl,
                  height: 180,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;

                    return const SizedBox(
                      height: 180,
                      child: Center(
                        child: CircularProgressIndicator(),
                      ),
                    );
                  },
                  errorBuilder: (context, error, stackTrace) {
                    return const SizedBox(
                      height: 100,
                      child: Center(
                        child: Text('Unable to load completion photo.'),
                      ),
                    );
                  },
                ),
              ),
            )
          else
            const Text('No completion photo available.'),
          const SizedBox(height: 12),
          _buildDetailRow(
            Icons.calendar_today,
            'Completed at',
            _formatTimestamp(completion['timestamp']),
          ),
          _buildDetailRow(
            Icons.person,
            'Worker ID',
            workerId?.toString() ?? 'Not available',
          ),
          _buildDetailRow(
            Icons.location_on,
            'Latitude',
            latitude?.toString() ?? 'Not available',
          ),
          _buildDetailRow(
            Icons.location_on,
            'Longitude',
            longitude?.toString() ?? 'Not available',
          ),
          _buildDetailRow(
            Icons.gps_fixed,
            'Location accuracy',
            accuracy != null ? '$accuracy m' : 'Not available',
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.area} - Checklists'),
        backgroundColor: Colors.orange.shade700,
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _firestore
            .collection('checklists')
            .where('area', isEqualTo: widget.area)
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
                'Error loading checklists: ${snapshot.error}',
              ),
            );
          }

          final documents = snapshot.data?.docs ?? [];

          if (documents.isEmpty) {
            return const Center(
              child: Text('No checklists found in this area.'),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: documents.length,
            itemBuilder: (context, index) {
              final doc = documents[index];
              final data = doc.data();

              final name = data['name'] is String
                  ? data['name'] as String
                  : 'Unnamed Checklist';

              final stateData = _getLatestStateData(data['states']);
              final state = stateData['state'] as String;

              final latest = stateData['latest'] as Map<String, dynamic>?;
              final completion =
                  stateData['completion'] as Map<String, dynamic>?;

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ExpansionTile(
                  leading: Icon(
                    state == 'clean'
                        ? Icons.check_circle
                        : state == 'inProgress'
                            ? Icons.pending
                            : Icons.cancel,
                    color: _getStateColor(state),
                  ),
                  title: Text(
                    name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 5),
                      Text(
                        'Status: ${_getStateLabel(state)}',
                        style: TextStyle(
                          color: _getStateColor(state),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (latest != null)
                        Text(
                          'Last updated: ${_formatTimestamp(latest['timestamp'])}',
                          style: const TextStyle(fontSize: 12),
                        ),
                    ],
                  ),
                  children: [
                    _buildCompletionEvidence(context, completion),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => _deleteChecklist(
                          doc.id,
                          name,
                        ),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.red,
                        ),
                        label: const Text(
                          'Delete Checklist',
                          style: TextStyle(color: Colors.red),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addChecklist,
        backgroundColor: Colors.orange.shade700,
        child: const Icon(Icons.add),
      ),
    );
  }
}
