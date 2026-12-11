package com.carriez.flutter_hbb

import android.util.Log
import android.view.KeyEvent

/**
 * Physical-keyboard remap layer for the local (controller) Android device.
 *
 * Captures physical keyboard events via the AccessibilityService's
 * `onKeyEvent` callback (see InputService) *before* the Android system
 * consumes them, so combinations the OS would otherwise swallow — Alt+Tab,
 * Ctrl+Esc, the Win key, etc. — can be forwarded to the remote session.
 *
 * Rules are pushed from Flutter (keyed by USB HID usage, the same namespace
 * as `physicalKeyMap` on the Dart side) and matched synchronously here,
 * because `onKeyEvent` must decide "consume or pass through" immediately.
 */
object KeyMapping {
    private const val TAG = "KeyMapping"

    /** One remap rule: a source combination and whether it is currently active. */
    data class Rule(
        val mods: Set<String>,      // subset of "alt","ctrl","shift","meta"
        val keyHid: Int,            // USB HID usage of the main key
        val enabled: Boolean,
    )

    /**
     * Master switch. When false every physical key passes straight through to
     * the system (current RustDesk behaviour).
     */
    @Volatile
    var enabled: Boolean = false

    /**
     * Whether a remote *controller* session is active. The AccessibilityService
     * runs in the controller app too (not only when this device is being
     * controlled), so MainService.isStart — which tracks screen-capture — is
     * always false here. Flutter pushes this flag on connect/disconnect.
     */
    @Volatile
    var sessionActive: Boolean = false

    @Volatile
    private var rules: List<Rule> = emptyList()

    /** Prefix of the channel method used to deliver a matched key to Flutter. */
    const val METHOD_HARDWARE_KEY = "on_hardware_key"

    fun setRules(enabled: Boolean, newRules: List<Rule>) {
        this.enabled = enabled
        this.rules = newRules
        Log.d(TAG, "setRules enabled=$enabled count=${newRules.size}")
    }

    /**
     * Decide whether [event] should be captured and forwarded. Modifier state is
     * read from the event itself, so a rule matches even though the physical
     * modifier keys are never separately "seen" by the app.
     */
    fun shouldCapture(event: KeyEvent): Boolean {
        if (!enabled) {
            Log.v(TAG, "skip: disabled")
            return false
        }
        if (!sessionActive) {
            Log.v(TAG, "skip: no session (enabled but sessionActive=false)")
            return false                 // only during an active remote session
        }
        val hid = toUsbHid(event.keyCode) ?: run {
            Log.v(TAG, "keyCode=${event.keyCode} not mapped to HID")
            return false
        }
        // A modifier key press alone is only captured if some rule's main key
        // is that modifier; otherwise let it pass so the OS keeps normal state.
        for (r in rules) {
            if (!r.enabled || r.keyHid != hid) continue
            // The main key matches; require that the *other* pressed modifiers
            // are a subset of the rule's declared modifiers.
            if (modifiersSatisfied(event, r.mods)) {
                Log.d(TAG, "capture keyCode=${event.keyCode} hid=0x${hid.toString(16)} mods=${r.mods}")
                return true
            }
        }
        Log.v(TAG, "no rule matched hid=0x${hid.toString(16)} (rules=${rules.size})")
        return false
    }

    private fun modifiersSatisfied(event: KeyEvent, ruleMods: Set<String>): Boolean {
        val alt = event.isAltPressed
        val ctrl = event.isCtrlPressed
        val shift = event.isShiftPressed
        val meta = event.isMetaPressed
        // Every modifier that is physically down must be declared by the rule.
        if (alt && "alt" !in ruleMods) return false
        if (ctrl && "ctrl" !in ruleMods) return false
        if (shift && "shift" !in ruleMods) return false
        if (meta && "meta" !in ruleMods) return false
        return true
    }

    /** Map an Android key code to the USB HID keyboard-page usage. */
    fun toUsbHid(keyCode: Int): Int? = when (keyCode) {
        KeyEvent.KEYCODE_TAB -> 0x2b
        KeyEvent.KEYCODE_ESCAPE -> 0x29
        KeyEvent.KEYCODE_ENTER -> 0x28
        KeyEvent.KEYCODE_SPACE -> 0x2c
        KeyEvent.KEYCODE_DEL -> 0x2a                 // Backspace
        KeyEvent.KEYCODE_FORWARD_DEL -> 0x4c         // Delete
        KeyEvent.KEYCODE_INSERT -> 0x49
        KeyEvent.KEYCODE_HOME, KeyEvent.KEYCODE_MOVE_HOME -> 0x4a
        KeyEvent.KEYCODE_MOVE_END -> 0x4d
        KeyEvent.KEYCODE_PAGE_UP -> 0x4b
        KeyEvent.KEYCODE_PAGE_DOWN -> 0x4e
        KeyEvent.KEYCODE_DPAD_UP -> 0x52
        KeyEvent.KEYCODE_DPAD_DOWN -> 0x51
        KeyEvent.KEYCODE_DPAD_LEFT -> 0x50
        KeyEvent.KEYCODE_DPAD_RIGHT -> 0x4f
        KeyEvent.KEYCODE_DPAD_CENTER -> 0x28
        KeyEvent.KEYCODE_ALT_LEFT, KeyEvent.KEYCODE_ALT_RIGHT -> 0xe2
        KeyEvent.KEYCODE_CTRL_LEFT, KeyEvent.KEYCODE_CTRL_RIGHT -> 0xe0
        KeyEvent.KEYCODE_SHIFT_LEFT, KeyEvent.KEYCODE_SHIFT_RIGHT -> 0xe1
        KeyEvent.KEYCODE_META_LEFT, KeyEvent.KEYCODE_META_RIGHT -> 0xe3  // Win key
        KeyEvent.KEYCODE_SYSRQ -> 0x46               // PrintScreen
        in KeyEvent.KEYCODE_F1..KeyEvent.KEYCODE_F12 ->
            0x3a + (keyCode - KeyEvent.KEYCODE_F1)   // F1=0x3a .. F12=0x45
        in KeyEvent.KEYCODE_A..KeyEvent.KEYCODE_Z ->
            0x04 + (keyCode - KeyEvent.KEYCODE_A)    // a=0x04 .. z=0x1d
        in KeyEvent.KEYCODE_1..KeyEvent.KEYCODE_9 ->
            0x1e + (keyCode - KeyEvent.KEYCODE_1)    // 1=0x1e .. 9=0x26
        KeyEvent.KEYCODE_0 -> 0x27
        else -> null
    }
}
