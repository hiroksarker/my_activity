import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/itinerary_provider.dart';
import '../models/itinerary_item.dart';

class AddItineraryItemDialog extends StatefulWidget {
  final int tripId;
  final String activityName; // Required: the activity to add time slots to

  /// When set, the dialog edits this time slot instead of adding one.
  final ItineraryItem? existingItem;

  const AddItineraryItemDialog({
    Key? key,
    required this.tripId,
    required this.activityName,
    this.existingItem,
  }) : super(key: key);

  @override
  State<AddItineraryItemDialog> createState() => _AddItineraryItemDialogState();
}

class _AddItineraryItemDialogState extends State<AddItineraryItemDialog> {
  final _formKey = GlobalKey<FormState>();
  late String _time;
  late String _notes;
  late String _selectedAmPm = 'AM';
  late int _selectedHour = 9;
  late int _selectedMinute = 0;

  @override
  void initState() {
    super.initState();
    _time = '09:00 AM';
    _notes = '';
    final existing = widget.existingItem;
    if (existing != null) {
      _notes = existing.notes;
      final minutes = existing.minutesOfDay;
      if (minutes >= 0) {
        final hour24 = minutes ~/ 60;
        _selectedAmPm = hour24 >= 12 ? 'PM' : 'AM';
        _selectedHour = hour24 % 12 == 0 ? 12 : hour24 % 12;
        // Snap to the minute choices offered by the dropdown.
        _selectedMinute = ((minutes % 60) ~/ 15) * 15;
      }
      _time = _formatTime();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existingItem == null
          ? 'Add Time Slot to ${widget.activityName}'
          : 'Edit Time Slot'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Time selection
              Row(
                children: [
                  // Hour dropdown
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: _selectedHour,
                      decoration: const InputDecoration(
                        labelText: 'Hour',
                      ),
                      items: List.generate(12, (index) {
                        final hour = index + 1;
                        return DropdownMenuItem(
                          value: hour,
                          child: Text(hour.toString().padLeft(2, '0')),
                        );
                      }),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() {
                            _selectedHour = value;
                            _updateTimeString();
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Minute dropdown
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: _selectedMinute,
                      decoration: const InputDecoration(
                        labelText: 'Minute',
                      ),
                      items: [0, 15, 30, 45].map((minute) {
                        return DropdownMenuItem(
                          value: minute,
                          child: Text(minute.toString().padLeft(2, '0')),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() {
                            _selectedMinute = value;
                            _updateTimeString();
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  // AM/PM dropdown
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _selectedAmPm,
                      decoration: const InputDecoration(
                        labelText: 'AM/PM',
                      ),
                      items: ['AM', 'PM'].map((period) {
                        return DropdownMenuItem(
                          value: period,
                          child: Text(period),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() {
                            _selectedAmPm = value;
                            _updateTimeString();
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: _notes,
                decoration: const InputDecoration(
                  labelText: 'Details',
                  hintText: 'Enter details for this time slot',
                ),
                maxLines: 3,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter some details';
                  }
                  return null;
                },
                onSaved: (value) => _notes = value!,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saveTimeSlot,
          child: Text(widget.existingItem == null ? 'Add Time Slot' : 'Save'),
        ),
      ],
    );
  }

  String _formatTime() =>
      '${_selectedHour.toString().padLeft(2, '0')}:${_selectedMinute.toString().padLeft(2, '0')} $_selectedAmPm';

  void _updateTimeString() {
    _time = _formatTime();
  }

  void _saveTimeSlot() async {
    if (_formKey.currentState!.validate()) {
      _formKey.currentState!.save();
      
      try {
        final provider = context.read<ItineraryProvider>();
        final existing = widget.existingItem;
        if (existing != null) {
          await provider.updateItineraryItem(
              existing.copyWith(time: _time, notes: _notes.trim()));
          if (mounted) Navigator.pop(context);
          return;
        }
        final item = ItineraryItem(
          id: DateTime.now().millisecondsSinceEpoch,
          tripId: widget.tripId,
          activity: widget.activityName,
          date: '', // No date needed
          time: _time,
          notes: _notes.trim(),
        );

        await provider.addItineraryItem(item);
        if (mounted) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Time slot added successfully')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error adding time slot: $e')),
          );
        }
      }
    }
  }
}
