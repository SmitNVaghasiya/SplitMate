import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../theme/tokens.dart';
import 'spendwise.dart';

// Shows the add-person dialog; returns the trimmed name, or null when cancelled.
// When onPickFromContacts is given, an extra "Pick from contacts" button is
// shown; tapping it closes this dialog (returning null) and invokes the
// callback so the caller can open its own contact picker.
Future<String?> showAddPersonDialog(BuildContext context, {VoidCallback? onPickFromContacts}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _AddPersonDialog(onPickFromContacts: onPickFromContacts),
  );
}

class _AddPersonDialog extends StatefulWidget {
  const _AddPersonDialog({this.onPickFromContacts});

  final VoidCallback? onPickFromContacts;

  @override
  State<_AddPersonDialog> createState() => _AddPersonDialogState();
}

class _AddPersonDialogState extends State<_AddPersonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isNotEmpty) Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;

    return AlertDialog(
      title: Text('Add Person', style: text.titleLarge),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            "Enter person's name to add them to your friends and groups.",
            style: text.bodyMedium!.copyWith(color: context.tokens.text2),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Name', hintText: 'e.g. Bhavik'),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
          if (widget.onPickFromContacts != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onPickFromContacts!();
                },
                icon: const Icon(Icons.contacts, size: 18),
                label: const Text('Pick from contacts'),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(foregroundColor: context.tokens.text2),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _controller.text.trim().isEmpty ? null : _submit,
          child: const Text('Add Person'),
        ),
      ],
    );
  }
}

// Screens with a runAction still writing.
final _running = <Object>{};

// Replaces the Kotlin ViewModel action wrappers: run a write, show a snackbar,
// and optionally leave the screen on success. A second tap while the first
// write runs does nothing, so a payment is not recorded twice.
Future<bool> runAction(
  BuildContext context,
  Future<void> Function() action, {
  required String success,
  required String failure,
  bool popOnSuccess = true,
  Future<void> Function()? onUndo,
  // The SnackBar's button after success, when there is no Undo.
  SnackBarAction? Function()? next,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final Object screen = context; // only compared, never used after the await
  if (!_running.add(screen)) return false;
  try {
    await action();
    messenger.showSnackBar(onUndo == null
        ? savedSnackBar(success, next?.call())
        : SnackBar(
            content: Text(success),
            duration: const Duration(seconds: 8),
            // Flutter keeps a snackbar with a button until tapped unless told not to.
            persist: false,
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () async {
                try {
                  await onUndo();
                } catch (e, st) {
                  debugPrint('undo failed: $e\n$st');
                  messenger.showSnackBar(const SnackBar(content: Text("Couldn't undo")));
                }
              },
            ),
          ));
    if (popOnSuccess && context.mounted && context.canPop()) context.pop();
    return true;
  } catch (e, st) {
    debugPrint('runAction failed: $e\n$st');
    messenger.showSnackBar(SnackBar(content: Text(failure)));
    return false;
  } finally {
    _running.remove(screen);
  }
}

// "Name in SplitMate" confirm step after picking a device contact; the name
// stays editable (e.g. "Rajkumar" saved as "Raj"). Returns null when cancelled.
Future<String?> showContactNameDialog(BuildContext context, {required String name, required String phone}) {
  final controller = TextEditingController(text: name);
  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      void submit() {
        final value = controller.text.trim();
        if (value.isNotEmpty) Navigator.of(dialogContext).pop(value);
      }

      return AlertDialog(
        title: const Text('Name in SplitMate'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Name'),
              onSubmitted: (_) => submit(),
            ),
            const SizedBox(height: 10),
            Text(phone, style: TextStyle(color: dialogContext.tokens.text3)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: TextButton.styleFrom(foregroundColor: dialogContext.tokens.text2),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: submit, child: const Text('Add')),
        ],
      );
    },
  );
}
