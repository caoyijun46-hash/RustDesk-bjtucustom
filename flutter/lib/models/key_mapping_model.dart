import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../common.dart';
import 'model.dart';
import 'platform_model.dart';

/// Manages the physical-keyboard remap rules for the local Android device.
///
/// The rules are stored as a local option (JSON) and pushed to the native
/// AccessibilityService layer via the `mChannel` method channel so it can
/// decide, synchronously in `InputService.onKeyEvent`, whether to capture a
/// physical key and forward it to the remote session.
///
/// A rule maps a *source* combination (the keys the user physically presses,
/// matched after modifiers are already down) to being forwarded as-is to the
/// remote. The main value is capturing combinations the Android OS would
/// otherwise swallow (Alt+Tab, Win key, Ctrl+Esc, ...).
class KeyMappingModel {
  KeyMappingModel(this.parent);

  final WeakReference<FFI> parent;

  /// Master switch. When off, all physical keys behave normally.
  bool enabled = false;

  /// Whether a remote controller session is currently live. Pushed to native
  /// together with the rules; capture only runs when both are true.
  bool sessionActive = false;

  /// The list of rules. Each rule: {hid, mods, enabled}.
  final List<KeyMappingRule> rules = [];

  static const String _kOption = 'keyboard-mapping';

  /// Default rules seeded on first run: the combinations Android swallows.
  static List<KeyMappingRule> defaultRules() => [
        KeyMappingRule(hid: 0x2b, mods: const {'alt'}, enabled: true),   // Alt+Tab
        KeyMappingRule(hid: 0x29, mods: const {'ctrl'}, enabled: true),  // Ctrl+Esc
        KeyMappingRule(hid: 0xe3, mods: const {}, enabled: true),       // Win key alone
        KeyMappingRule(hid: 0x2b, mods: const {'meta'}, enabled: true),  // Win+Tab
        KeyMappingRule(hid: 0x4c, mods: const {'ctrl', 'alt'}, enabled: true), // Ctrl+Alt+Del
      ];

  void refreshFromLocal() {
    final raw = bind.mainGetLocalOption(key: _kOption);
    if (raw.isEmpty) {
      rules
        ..clear()
        ..addAll(defaultRules());
      pushToNative();
      return;
    }
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      enabled = map['enabled'] as bool? ?? false;
      final list = (map['rules'] as List?) ?? [];
      rules
        ..clear()
        ..addAll(list.map((e) => KeyMappingRule.fromMap(e as Map<String, dynamic>)));
    } catch (e) {
      debugPrint('KeyMappingModel.refreshFromLocal parse error: $e');
    }
    pushToNative();
  }

  void save() {
    final map = {
      'enabled': enabled,
      'rules': rules.map((e) => e.toMap()).toList(),
    };
    bind.mainSetLocalOption(key: _kOption, value: jsonEncode(map));
    pushToNative();
  }

  /// Push the current state to the native AccessibilityService.
  Future<void> pushToNative() async {
    if (!isAndroid) return;
    try {
      await parent.target?.invokeMethod('set_key_rules', {
        'enabled': enabled,
        'sessionActive': sessionActive,
        'rules': rules.map((e) => e.toMap()).toList(),
      });
    } catch (e) {
      debugPrint('KeyMappingModel.pushToNative error: $e');
    }
  }
}

class KeyMappingRule {
  KeyMappingRule({required this.hid, required this.mods, this.enabled = true});

  /// USB HID usage of the main key (keyboard page 0x07).
  final int hid;

  /// Modifiers that must be down: subset of 'alt','ctrl','shift','meta'.
  final Set<String> mods;

  bool enabled;

  Map<String, dynamic> toMap() => {
        'hid': hid,
        'mods': mods.toList(),
        'enabled': enabled,
      };

  factory KeyMappingRule.fromMap(Map<String, dynamic> m) => KeyMappingRule(
        hid: m['hid'] as int,
        mods: ((m['mods'] as List?) ?? []).map((e) => e as String).toSet(),
        enabled: m['enabled'] as bool? ?? true,
      );

  /// Human-readable label, e.g. "Alt + Tab".
  String get label {
    final parts = <String>[];
    if (mods.contains('ctrl')) parts.add('Ctrl');
    if (mods.contains('alt')) parts.add('Alt');
    if (mods.contains('shift')) parts.add('Shift');
    if (mods.contains('meta')) parts.add('Win');
    parts.add(_keyName(hid));
    return parts.join(' + ');
  }

  static String _keyName(int hid) {
    const names = {
      0x2b: 'Tab',
      0x29: 'Esc',
      0x28: 'Enter',
      0x2c: 'Space',
      0x4c: 'Delete',
      0xe3: 'Win',
      0xe2: 'Alt',
      0xe0: 'Ctrl',
      0xe1: 'Shift',
    };
    if (names.containsKey(hid)) return names[hid]!;
    if (hid >= 0x04 && hid <= 0x1d) {
      return String.fromCharCode(0x41 + (hid - 0x04)); // A-Z
    }
    if (hid >= 0x3a && hid <= 0x45) return 'F${hid - 0x3a + 1}';
    return '0x${hid.toRadixString(16)}';
  }
}
