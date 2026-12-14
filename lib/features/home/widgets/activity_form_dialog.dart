import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../activities/models/activity.dart';
import '../../activities/models/activity_enums.dart';
import '../../activities/providers/activity_provider.dart';
import '../../../core/design_system/forms/modern_form_scaffold.dart';
import '../../../core/design_system/forms/modern_text_field.dart';
import '../../../core/design_system/forms/modern_dropdown.dart';

class ActivityFormDialog extends StatefulWidget {
  final Activity? activity;
  final Function(Activity)? onActivityCreated;

  /// Date for a new activity (e.g. the day selected in the calendar).
  final DateTime? initialDate;

  const ActivityFormDialog({
    super.key,
    this.activity,
    this.onActivityCreated,
    this.initialDate,
  });

  @override
  State<ActivityFormDialog> createState() => _ActivityFormDialogState();
}

class _ActivityFormDialogState extends State<ActivityFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _categoryController = TextEditingController();

  late ActivityStatus _selectedStatus;
  late ActivityPriority _priority;
  late DateTime _date;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _selectedStatus = widget.activity?.status ?? ActivityStatus.active;
    _priority = widget.activity?.priority ?? ActivityPriority.regular;
    final now = DateTime.now();
    final initial = widget.initialDate;
    _date = widget.activity?.timestamp ??
        (initial == null
            ? now
            // Keep the current time of day on the chosen date.
            : DateTime(initial.year, initial.month, initial.day, now.hour,
                now.minute));

    if (widget.activity != null) {
      _titleController.text = widget.activity!.title;
      _descriptionController.text = widget.activity!.description;
      _categoryController.text = widget.activity!.category;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _date = DateTime(
          picked.year, picked.month, picked.day, _date.hour, _date.minute));
    }
  }

  Future<void> _saveActivity() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    final provider = context.read<ActivityProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      if (widget.activity == null) {
        final created = await provider.addActivity(
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim(),
          category: _categoryController.text.trim(),
          type: ActivityType.expense,
          status: ActivityStatus.active,
          priority: _priority,
          timestamp: _date,
        );
        widget.onActivityCreated?.call(created);
      } else {
        final updatedActivity = widget.activity!.copyWith(
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim(),
          category: _categoryController.text.trim(),
          status: _selectedStatus,
          priority: _priority,
          timestamp: _date,
        );
        await provider.updateActivity(updatedActivity);
      }
      navigator.pop();
    } catch (e) {
      // Saving errors used to be unhandled and the dialog closed anyway.
      if (mounted) setState(() => _saving = false);
      messenger?.showSnackBar(
        SnackBar(content: Text('Could not save the activity: $e')),
      );
    }
  }

  static String _priorityLabel(ActivityPriority p) => switch (p) {
        ActivityPriority.low => 'Low',
        ActivityPriority.regular => 'Regular',
        ActivityPriority.high => 'High',
        ActivityPriority.urgent => 'Urgent',
        ActivityPriority.default_ => 'Default',
        ActivityPriority.important => 'Important',
      };

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: Container(
        constraints: const BoxConstraints(
          maxWidth: 500,
          maxHeight: 600,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: ModernFormScaffold(
          title: widget.activity == null ? 'Add Activity' : 'Edit Activity',
          onSave: _saveActivity,
          onCancel: () => Navigator.of(context).pop(),
          saveButtonText: widget.activity == null ? 'Add' : 'Update',
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                // Basic Information Section
                ModernFormSection(
                  title: 'Activity Details',
                  icon: Icons.task_alt,
                  children: [
                    ModernTextField(
                      controller: _titleController,
                      label: 'Title',
                      hintText: 'Enter activity title',
                      prefixIcon: Icons.title,
                      required: true,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter a title';
                        }
                        return null;
                      },
                    ),
                    ModernTextArea(
                      controller: _descriptionController,
                      label: 'Description',
                      hintText: 'Enter activity description',
                      minLines: 2,
                      maxLines: 4,
                      required: true,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter a description';
                        }
                        return null;
                      },
                    ),
                    ModernTextField(
                      controller: _categoryController,
                      label: 'Category',
                      hintText: 'Enter category',
                      prefixIcon: Icons.category,
                      required: true,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter a category';
                        }
                        return null;
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.event),
                      title: const Text('Date'),
                      subtitle: Text(
                          '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}'),
                      trailing: TextButton(
                        onPressed: _pickDate,
                        child: const Text('Change'),
                      ),
                    ),
                  ],
                ),

                // Status and Priority Section
                ModernFormSection(
                  title: 'Status & Priority',
                  icon: Icons.settings,
                  children: [
                    ModernDropdown<ActivityStatus>(
                      value: _selectedStatus,
                      label: 'Status',
                      prefixIcon: Icons.flag,
                      enabled: widget.activity != null,
                      items: ActivityStatus.values.map((status) {
                        return DropdownMenuItem(
                          value: status,
                          child: Text(status.toString().split('.').last),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _selectedStatus = value);
                        }
                      },
                    ),
                    
                    ModernDropdown<ActivityPriority>(
                      value: _priority,
                      label: 'Priority',
                      prefixIcon: Icons.priority_high,
                      items: ActivityPriority.values.map((priority) {
                        return DropdownMenuItem(
                          value: priority,
                          child: Text(_priorityLabel(priority)),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _priority = value);
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
} 