package com.horizonloop.desktop.gallery

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.HzControlState
import com.horizonloop.desktop.HzIcons
import com.horizonloop.desktop.HzSearchField
import com.horizonloop.desktop.HzSelect
import com.horizonloop.desktop.HzSelectOption
import com.horizonloop.desktop.HzSize
import com.horizonloop.desktop.HzTextField
import com.horizonloop.desktop.HzValidation

/** `playground/src/sections/inputs.tsx` SDKS. */
private val SDKS = listOf(
    HzSelectOption("runtime-21", "Runtime 21", HzIcons.Cpu, "LTS"),
    HzSelectOption("runtime-17", "Runtime 17", HzIcons.Cpu, "LTS"),
    HzSelectOption("native-image", "Native image", HzIcons.Zap, group = "Native"),
    HzSelectOption("native-preview", "Native preview", HzIcons.Zap, disabled = true, group = "Native"),
)

/** Web `Select` DEFAULT_OPTIONS (the playground's SDK_OPTIONS). */
private val SDK_OPTIONS = listOf(
    HzSelectOption("runtime-21", "Runtime 21 · LTS"),
    HzSelectOption("runtime-17", "Runtime 17 · LTS"),
    HzSelectOption("native-image", "Native image"),
    HzSelectOption("native-preview", "Native preview", disabled = true),
)

/** An uncontrolled text field (web `defaultValue`). */
@Composable
private fun Field(
    initial: String,
    size: HzSize = HzSize.Md,
    placeholder: String? = null,
    enabled: Boolean = true,
    state: HzControlState? = null,
    clearable: Boolean = false,
    mono: Boolean = false,
) {
    HzTextField(
        rememberTextFieldState(initial), Modifier.fillMaxWidth(), size = size, placeholder = placeholder,
        enabled = enabled, state = state, clearable = clearable, mono = mono,
    )
}

/** An uncontrolled select (web `defaultValue`). */
@Composable
private fun Choice(
    options: List<HzSelectOption>,
    initial: String,
    open: Boolean? = null,
    placeholder: String? = null,
    size: HzSize = HzSize.Md,
    validation: HzValidation? = null,
    enabled: Boolean = true,
) {
    var value by remember { mutableStateOf(initial) }
    HzSelect(
        options, value, { value = it }, Modifier.fillMaxWidth(), open = open, onOpenChange = if (open != null) ({}) else null,
        placeholder = placeholder, size = size, enabled = enabled, validation = validation,
    )
}

/** Stories: text-field, search-field-pill, select-open, select-states. */
val fieldStories: List<Story>
    get() = listOf(
        Story("text-field", 392, 502) {
            SpecimenFrame("TextField") {
                Stack(16.dp) {
                    Field("feature/rate-table")
                    Field("", placeholder = "Project name")
                    Field("hover", state = HzControlState.Hover)
                    Field("focused", state = HzControlState.Focused)
                    Field("disabled", enabled = false)
                    Field("clearable", clearable = true)
                    Field("src/lib/cn.ts", mono = true)
                    Field("small", size = HzSize.Sm)
                    Field("large", size = HzSize.Lg)
                }
            }
        },
        // `className="rounded-full"` on the web: a CircleShape well, focus glow included; lg is the taller size.
        Story("search-field-pill", 392, 330) {
            SpecimenFrame("SearchField, pill") {
                Stack(16.dp) {
                    HzSearchField(rememberTextFieldState(), Modifier.fillMaxWidth(), placeholder = "Search shifts", shortcut = listOf("⌘", "K"), shape = CircleShape)
                    HzSearchField(rememberTextFieldState("night shift"), Modifier.fillMaxWidth(), shape = CircleShape)
                    HzSearchField(rememberTextFieldState(), Modifier.fillMaxWidth(), placeholder = "Search people", state = HzControlState.Focused, shape = CircleShape)
                    HzSearchField(rememberTextFieldState(), Modifier.fillMaxWidth(), placeholder = "Search everything", size = HzSize.Lg, shape = CircleShape)
                }
            }
        },
        Story("select-open", 392, 340) {
            SpecimenFrame("Select (open)") {
                Stack(16.dp) {
                    val open = if (LocalStoryShot.current) true else null
                    Box(Modifier.heightIn(min = 230.dp)) { Choice(SDKS, "runtime-17", open = open) }
                }
            }
        },
        Story("select-states", 392, 372) {
            SpecimenFrame("Select states") {
                Stack(16.dp) {
                    Choice(SDKS, "runtime-17")
                    Choice(SDK_OPTIONS, "", placeholder = "Choose a runtime")
                    Choice(SDK_OPTIONS, "runtime-21", size = HzSize.Sm)
                    Choice(SDK_OPTIONS, "runtime-21", size = HzSize.Lg)
                    Choice(SDK_OPTIONS, "runtime-21", validation = HzValidation.Error)
                    Choice(SDK_OPTIONS, "runtime-21", enabled = false)
                }
            }
        },
    )
