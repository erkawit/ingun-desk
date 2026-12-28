package com.ingun.desk

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.accessibilityservice.GestureDescription.StrokeDescription
import android.content.Intent
import android.graphics.Path
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/** Touches and types on this screen for the device that is connected. */
class Hands : AccessibilityService() {
    override fun onServiceConnected() { me = this }
    override fun onUnbind(intent: Intent?): Boolean {
        me = null
        return super.onUnbind(intent)
    }
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}
    override fun onInterrupt() {}

    // ---- Touch. A finger that moves is a chain of short strokes, each of
    // which starts when Android is done with the one before.

    private var x = 0f
    private var y = 0f
    private var path: Path? = null
    private var stroke: StrokeDescription? = null
    private var down = false
    private var busy = false
    private var moved = false
    private var since = 0L

    fun touchDown(px: Float, py: Float) {
        if (down) touchUp(x, y)
        x = px; y = py
        down = true
        moved = false
        since = SystemClock.uptimeMillis()
        path = Path().apply { moveTo(px, py) }
        stroke = null
        if (Build.VERSION.SDK_INT >= 26 && !busy) next()
    }

    fun touchMove(px: Float, py: Float) {
        if (!down || (px == x && py == y)) return
        path?.lineTo(px, py)
        x = px; y = py
        moved = true
        if (Build.VERSION.SDK_INT >= 26 && !busy) next()
    }

    fun touchUp(px: Float, py: Float) {
        if (!down) return
        if (px != x || py != y) {
            path?.lineTo(px, py)
            x = px; y = py
            moved = true
        }
        down = false
        if (Build.VERSION.SDK_INT >= 26) {
            if (!busy) next()
        } else {
            // Older phones take a gesture only as a whole.
            val time = (SystemClock.uptimeMillis() - since).coerceIn(40, 5000)
            path?.let { send(StrokeDescription(it, 0, time)) }
            path = null
        }
    }

    @Suppress("NewApi")
    private fun next() {
        val p = path ?: return
        val old = stroke
        val now = SystemClock.uptimeMillis()
        // Nothing new: a finger that rests needs no further strokes.
        if (old != null && down && !moved) return
        val time = (now - since).coerceIn(8, 60)
        since = now
        moved = false
        val s = if (old == null) StrokeDescription(p, 0, if (down) 8 else 45, down) else old.continueStroke(p, 0, time, down)
        stroke = if (down) s else null
        path = if (down) Path().apply { moveTo(x, y) } else null
        send(s)
    }

    private fun send(s: StrokeDescription) {
        busy = dispatchGesture(GestureDescription.Builder().addStroke(s).build(), object : GestureResultCallback() {
            override fun onCompleted(g: GestureDescription?) {
                busy = false
                if (Build.VERSION.SDK_INT >= 26 && (moved || !down)) next()
            }

            override fun onCancelled(g: GestureDescription?) {
                // Somebody touched the screen itself. The rest starts anew.
                busy = false
                stroke = null
                if (!down) path = null
            }
        }, null)
    }

    // ---- The wheel becomes a swipe

    private var dx = 0f
    private var dy = 0f
    private var swiping = false

    fun scroll(px: Float, py: Float, ax: Float, ay: Float, w: Int, h: Int) {
        dx += ax * 2
        dy += ay * 2
        if (swiping || down || busy) return
        val sx = dx.coerceIn(-w * 0.6f, w * 0.6f)
        val sy = dy.coerceIn(-h * 0.6f, h * 0.6f)
        dx = 0f
        dy = 0f
        val m = 40f
        val p = Path().apply {
            moveTo(px.coerceIn(m, w - m), py.coerceIn(m * 2, h - m * 2))
            lineTo((px - sx).coerceIn(m, w - m), (py - sy).coerceIn(m * 2, h - m * 2))
        }
        swiping = dispatchGesture(GestureDescription.Builder().addStroke(StrokeDescription(p, 0, 90)).build(), object : GestureResultCallback() {
            override fun onCompleted(g: GestureDescription?) = done()
            override fun onCancelled(g: GestureDescription?) = done()
            private fun done() {
                swiping = false
                if (dx != 0f || dy != 0f) scroll(px, py, 0f, 0f, w, h)
            }
        }, null)
    }

    // ---- Text, in the field that has the focus

    private fun field(): AccessibilityNodeInfo? = findFocus(AccessibilityNodeInfo.FOCUS_INPUT)

    private fun edit(change: (text: String, from: Int, to: Int) -> Pair<String, Int>) {
        val f = field() ?: return
        // A hint counts as text on some phones.
        val hint = Build.VERSION.SDK_INT >= 26 && f.isShowingHintText
        val old = if (hint) "" else f.text?.toString() ?: ""
        val a = f.textSelectionStart.let { if (it < 0 || hint) old.length else minOf(it, old.length) }
        val b = f.textSelectionEnd.let { if (it < 0 || hint) old.length else minOf(it, old.length) }
        val (text, at) = change(old, minOf(a, b), maxOf(a, b))
        if (text != old) f.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, Bundle().apply {
            putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, text)
        })
        f.performAction(AccessibilityNodeInfo.ACTION_SET_SELECTION, Bundle().apply {
            putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, at)
            putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, at)
        })
    }

    fun type(s: String) = edit { t, a, b -> t.replaceRange(a, b, s) to a + s.length }

    fun global(what: String) {
        when (what) {
            "home" -> performGlobalAction(GLOBAL_ACTION_HOME)
            "back" -> performGlobalAction(GLOBAL_ACTION_BACK)
            "recents" -> performGlobalAction(GLOBAL_ACTION_RECENTS)
            "notifications" -> performGlobalAction(GLOBAL_ACTION_NOTIFICATIONS)
            "lock" -> if (Build.VERSION.SDK_INT >= 28) performGlobalAction(GLOBAL_ACTION_LOCK_SCREEN)
            // A letter may be made of several marks; one press takes one, as the keyboard does.
            "erase" -> edit { t, a, b ->
                if (a != b) t.removeRange(a, b) to a
                else if (a == 0) t to 0
                else t.offsetByCodePoints(a, -1).let { t.removeRange(it, a) to it }
            }
            "delete" -> edit { t, a, b ->
                if (a != b) t.removeRange(a, b) to a
                else if (a == t.length) t to a
                else t.removeRange(a, t.offsetByCodePoints(a, 1)) to a
            }
            "left" -> edit { t, a, b -> t to if (a != b) a else maxOf(0, a - 1) }
            "right" -> edit { t, a, b -> t to if (a != b) b else minOf(t.length, a + 1) }
            "enter" -> {
                val f = field() ?: return
                if (f.isMultiLine) type("\n")
                else if (Build.VERSION.SDK_INT >= 30) f.performAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_IME_ENTER.id)
            }
            "selectAll" -> field()?.let { f ->
                f.performAction(AccessibilityNodeInfo.ACTION_SET_SELECTION, Bundle().apply {
                    putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_START_INT, 0)
                    putInt(AccessibilityNodeInfo.ACTION_ARGUMENT_SELECTION_END_INT, f.text?.length ?: 0)
                })
            }
            "copy" -> field()?.performAction(AccessibilityNodeInfo.ACTION_COPY)
            "cut" -> field()?.performAction(AccessibilityNodeInfo.ACTION_CUT)
            "paste" -> field()?.performAction(AccessibilityNodeInfo.ACTION_PASTE)
        }
    }

    companion object {
        /** The running service; null until the person turns it on. */
        var me: Hands? = null
    }
}
