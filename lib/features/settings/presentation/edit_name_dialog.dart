import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../auth/models/app_user.dart';
import '../profile_name.dart';

/// True once the server has the new name; false when it was left as it was.
Future<bool> showEditNameDialog(BuildContext context, AppUser me) async =>
    await showDialog<bool>(
      context: context,
      // Inside the shell, so an incoming alert appears above it.
      useRootNavigator: false,
      builder: (_) => EditNameDialog(me: me),
    ) ??
    false;

class EditNameDialog extends ConsumerStatefulWidget {
  const EditNameDialog({super.key, required this.me});

  final AppUser me;

  @override
  ConsumerState<EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends ConsumerState<EditNameDialog> {
  late final TextEditingController _name = TextEditingController(text: widget.me.name);
  bool _saving = false;
  String? _problem;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final String name = _name.text.trim();
    if (_saving) return;
    if (name.isEmpty) {
      setState(() => _problem = 'Enter your name.');
      return;
    }
    setState(() {
      _saving = true;
      _problem = null;
    });
    String? problem;
    try {
      problem = switch (await ref.read(profileNameUpdaterProvider).update(widget.me, name)) {
        NameChange.everywhere => null,
        NameChange.partly =>
          'Saved, but not everyone you\'re connected to will see it yet. Save again to retry.',
        NameChange.unconfirmed => 'Not confirmed yet. Your name will change when you\'re back online.',
      };
    } catch (_) {
      problem = 'Couldn\'t save your name. Check your connection and try again.';
    }
    if (!mounted) return;
    if (problem == null) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        _saving = false;
        _problem = problem;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Your name'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'The people you\'re connected to see this name.',
              style: context.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _name,
              autofocus: true,
              enabled: !_saving,
              maxLength: maxNameLength,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              decoration: InputDecoration(
                labelText: 'Name',
                errorText: _problem,
                errorMaxLines: 3,
                counterText: '',
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving…' : 'Save')),
      ],
    );
  }
}
