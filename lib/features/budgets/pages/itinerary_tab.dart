import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/itinerary_provider.dart';
import '../models/itinerary_item.dart';
import 'add_activity_dialog.dart';
import 'add_itinerary_item_dialog.dart';
import '../../../widgets/green_pills_wallpaper.dart';
import '../../../widgets/confirmation_dialog.dart';

class ItineraryTab extends StatefulWidget {
  final int tripId;
  const ItineraryTab({required this.tripId});

  @override
  State<ItineraryTab> createState() => _ItineraryTabState();
}

class _ItineraryTabState extends State<ItineraryTab> {
  @override
  void initState() {
    super.initState();
    Provider.of<ItineraryProvider>(context, listen: false).loadItinerary(widget.tripId);
  }

  @override
  Widget build(BuildContext context) {
    return GreenPillsWallpaper(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Consumer<ItineraryProvider>(
          builder: (context, provider, _) {
            final items = provider.items.where((item) => item.tripId == widget.tripId).toList();
            
            if (items.isEmpty) {
              return Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.event_note, size: 64, color: Colors.blueGrey),
                    SizedBox(height: 16),
                    Text('No activities yet', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    SizedBox(height: 8),
                    Text('Tap + to add your first activity!', style: TextStyle(color: Colors.grey)),
                  ],
                ),
              );
            }

            // Group by activity name
            final activities = <String, List<ItineraryItem>>{};
            for (var item in items) {
              activities.putIfAbsent(item.activity, () => []).add(item);
            }

            // Sort time slots by clock time ("01:00 PM" after "09:00 AM").
            activities.forEach((_, items) {
              items.sort((a, b) => a.minutesOfDay.compareTo(b.minutesOfDay));
            });

            return ListView.builder(
              padding: EdgeInsets.all(16),
              itemCount: activities.length,
              itemBuilder: (context, index) {
                final activityName = activities.keys.elementAt(index);
                final activityItems = activities[activityName]!;
                final hasTimeSlots = activityItems.any((item) => !item.isPlaceholder);
                
                return Card(
                  margin: EdgeInsets.only(bottom: 16),
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Activity header
                      Container(
                        padding: EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.event, color: Colors.blue),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                activityName,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue.shade900,
                                ),
                              ),
                            ),
                            _ActionIcon(
                              icon: Icons.edit_rounded,
                              color: Colors.orange,
                              tooltip: 'Edit activity name',
                              onTap: () => _showEditActivityDialog(context, activityName),
                            ),
                            SizedBox(width: 4),
                            _ActionIcon(
                              icon: Icons.delete_rounded,
                              color: Colors.red,
                              tooltip: 'Delete activity',
                              onTap: () => _tryDeleteActivity(context, activityName, activityItems),
                            ),
                            SizedBox(width: 4),
                            _ActionIcon(
                              icon: Icons.add_circle_rounded,
                              color: Colors.blue,
                              tooltip: 'Add time slot',
                              onTap: () => _showAddTimeSlotDialog(context, activityName),
                            ),
                          ],
                        ),
                      ),
                      // Time slots or placeholder
                      if (!hasTimeSlots)
                        Container(
                          padding: EdgeInsets.all(16),
                          child: Center(
                            child: Text(
                              'No time slots yet. Tap + to add.',
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                        )
                      else
                        ...activityItems.where((item) => !item.isPlaceholder).map((item) => Container(
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: Colors.grey.shade200,
                                width: 1,
                              ),
                            ),
                          ),
                          child: ListTile(
                            leading: Container(
                              padding: EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                item.time,
                                style: TextStyle(
                                  color: Colors.blue.shade900,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            title: Text(item.notes),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _ActionIcon(
                                  icon: Icons.edit_rounded,
                                  color: Colors.teal,
                                  tooltip: 'Edit time slot',
                                  onTap: () => _showEditTimeSlotDialog(context, item),
                                ),
                                SizedBox(width: 4),
                                _ActionIcon(
                                  icon: Icons.delete_rounded,
                                  color: Colors.red,
                                  tooltip: 'Delete time slot',
                                  onTap: () => _deleteTimeSlot(context, item),
                                ),
                              ],
                            ),
                          ),
                        )).toList(),
                    ],
                  ),
                );
              },
            );
          },
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () => _showAddActivityDialog(context),
          child: Icon(Icons.add),
          backgroundColor: Colors.blue,
        ),
      ),
    );
  }

  void _showAddActivityDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => ChangeNotifierProvider.value(
        value: context.read<ItineraryProvider>(),
        child: AddActivityDialog(tripId: widget.tripId),
      ),
    );
  }

  void _showAddTimeSlotDialog(BuildContext context, String activityName) {
    showDialog(
      context: context,
      builder: (_) => ChangeNotifierProvider.value(
        value: context.read<ItineraryProvider>(),
        child: AddItineraryItemDialog(
          tripId: widget.tripId,
          activityName: activityName,
        ),
      ),
    );
  }

  Future<void> _showEditActivityDialog(
      BuildContext context, String activityName) async {
    final provider = context.read<ItineraryProvider>();
    final messenger = ScaffoldMessenger.of(context);
    final controller = TextEditingController(text: activityName);
    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rename activity'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Activity Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (newName == null || newName.isEmpty || newName == activityName) return;
    final exists = provider.items
        .any((i) => i.tripId == widget.tripId && i.activity == newName);
    if (exists) {
      messenger.showSnackBar(
        SnackBar(content: Text('An activity called "$newName" already exists')),
      );
      return;
    }
    await provider.renameActivity(widget.tripId, activityName, newName);
  }

  void _tryDeleteActivity(
      BuildContext context, String activityName, List<ItineraryItem> items) {
    // Capture these now: the dialog's own context is gone once it closes,
    // which made the old delete throw and then pop the whole trip page.
    final provider = context.read<ItineraryProvider>();
    final slots = items.where((item) => !item.isPlaceholder).length;
    showDialog(
      context: context,
      builder: (_) => ConfirmationDialog(
        title: 'Delete Activity',
        content: slots == 0
            ? 'Delete "$activityName"?'
            : 'Delete "$activityName" and its $slots time '
                '${slots == 1 ? 'slot' : 'slots'}?',
        icon: Icons.delete_rounded,
        iconColor: Colors.red,
        onConfirm: () =>
            provider.deleteActivity(widget.tripId, activityName),
      ),
    );
  }

  void _showEditTimeSlotDialog(BuildContext context, ItineraryItem item) {
    showDialog(
      context: context,
      builder: (_) => ChangeNotifierProvider.value(
        value: context.read<ItineraryProvider>(),
        child: AddItineraryItemDialog(
          tripId: widget.tripId,
          activityName: item.activity,
          existingItem: item,
        ),
      ),
    );
  }

  void _deleteTimeSlot(BuildContext context, ItineraryItem item) {
    final provider = context.read<ItineraryProvider>();
    showDialog(
      context: context,
      builder: (_) => ConfirmationDialog(
        title: 'Delete Time Slot',
        content: 'Delete the ${item.time} slot?',
        icon: Icons.delete_rounded,
        iconColor: Colors.red,
        onConfirm: () => provider.deleteItineraryItem(item.id, item.tripId),
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  const _ActionIcon({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 20),
        ),
      ),
    );
  }
}