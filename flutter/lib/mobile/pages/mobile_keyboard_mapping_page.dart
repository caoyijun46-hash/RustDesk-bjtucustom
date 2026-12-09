import 'package:flutter/material.dart';

import '../../common.dart';
import '../../models/key_mapping_model.dart';
import '../../models/model.dart';
/// Settings page for the physical-keyboard remap layer on Android.
///
/// Lets the user enable capture and manage the list of key combinations that
/// are intercepted before the Android system consumes them and forwarded to
/// the remote session (Alt+Tab, Win key, Ctrl+Esc, ...).
class MobileKeyboardMappingPage extends StatefulWidget {
  const MobileKeyboardMappingPage({super.key});

  @override
  State<MobileKeyboardMappingPage> createState() =>
      _MobileKeyboardMappingPageState();
}

class _MobileKeyboardMappingPageState extends State<MobileKeyboardMappingPage> {
  KeyMappingModel get _model => gFFI.keyMappingModel;

  @override
  void initState() {
    super.initState();
    _model.refreshFromLocal();
  }

  Future<void> _setEnabled(bool v) async {
    setState(() => _model.enabled = v);
    _model.save();
  }

  Future<void> _toggleRule(KeyMappingRule rule, bool v) async {
    setState(() => rule.enabled = v);
    _model.save();
  }

  Future<void> _deleteRule(KeyMappingRule rule) async {
    setState(() => _model.rules.remove(rule));
    _model.save();
  }

  Future<void> _addRule() async {
    final rule = await showDialog<KeyMappingRule>(
      context: context,
      builder: (_) => const _AddRuleDialog(),
    );
    if (rule != null) {
      setState(() => _model.rules.add(rule));
      _model.save();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(translate('Physical keyboard mapping'))),
      body: ListView(
        children: [
          SwitchListTile(
            title: Text(translate('Enable key capture')),
            subtitle: Text(translate(
                'Intercept selected combinations before the system and send them to the remote device. Requires the RustDesk Input accessibility service.')),
            value: _model.enabled,
            onChanged: _setEnabled,
          ),
          ListTile(
            leading: const Icon(Icons.accessibility_new),
            title: Text(translate('Open accessibility settings')),
            subtitle: Text(translate(
                'Key capture requires the RustDesk Input accessibility service to be enabled in system settings.')),
            trailing: const Icon(Icons.arrow_forward_ios),
            onTap: () async {
              try {
                await gFFI.invokeMethod('open_accessibility_settings', null);
              } catch (_) {}
            },
          ),
          const Divider(),
          for (final rule in _model.rules)
            ListTile(
              title: Text(rule.label),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Switch(
                    value: rule.enabled,
                    onChanged: (v) => _toggleRule(rule, v),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _deleteRule(rule),
                  ),
                ],
              ),
            ),
          ListTile(
            leading: const Icon(Icons.add),
            title: Text(translate('Add combination')),
            onTap: _addRule,
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              translate(
                  'Note: the accessibility service must be enabled for capture to work. Some device ROMs do not deliver certain system combinations to accessibility services.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

/// Dialog to pick modifiers + a main key for a new rule.
class _AddRuleDialog extends StatefulWidget {
  const _AddRuleDialog();

  @override
  State<_AddRuleDialog> createState() => _AddRuleDialogState();
}

class _AddRuleDialogState extends State<_AddRuleDialog> {
  final Set<String> _mods = {};
  int _hid = 0x2b; // Tab

  static const _modOptions = <String, String>{
    'ctrl': 'Ctrl',
    'alt': 'Alt',
    'shift': 'Shift',
    'meta': 'Win',
  };

  static const _keyOptions = <int, String>{
    0x2b: 'Tab',
    0x29: 'Esc',
    0x28: 'Enter',
    0x2c: 'Space',
    0x4c: 'Delete',
    0x49: 'Insert',
    0x4a: 'Home',
    0x4d: 'End',
    0x4b: 'PageUp',
    0x4e: 'PageDown',
    0x4f: 'Right',
    0x50: 'Left',
    0x51: 'Down',
    0x52: 'Up',
    0xe3: 'Win',
    0x2a: 'Backspace',
  };

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(translate('Add combination')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(translate('Modifiers')),
            Wrap(
              spacing: 8,
              children: [
                for (final e in _modOptions.entries)
                  FilterChip(
                    label: Text(e.value),
                    selected: _mods.contains(e.key),
                    onSelected: (v) => setState(() {
                      if (v) {
                        _mods.add(e.key);
                      } else {
                        _mods.remove(e.key);
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(translate('Key')),
            DropdownButton<int>(
              isExpanded: true,
              value: _hid,
              items: [
                for (final e in _keyOptions.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) => setState(() => _hid = v ?? _hid),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(translate('Cancel')),
        ),
        TextButton(
          onPressed: () => Navigator.pop(
              context, KeyMappingRule(hid: _hid, mods: Set.of(_mods))),
          child: Text(translate('OK')),
        ),
      ],
    );
  }
}
