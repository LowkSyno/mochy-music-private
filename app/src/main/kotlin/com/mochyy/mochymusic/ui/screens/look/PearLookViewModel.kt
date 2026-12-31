// gets realidkroo's pearmochy from its own github page and switches it on and off, the module itself is never changed

package com.mochyy.mochymusic.ui.screens.look

import android.content.Context
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import com.mochyy.mochymusic.constants.PlayerStyle
import com.mochyy.mochymusic.constants.PlayerStyleKey
import com.mochyy.mochymusic.modules.ModuleRegistry
import com.mochyy.mochymusic.modules.SourceModules
import com.mochyy.mochymusic.ui.screens.settings.modules.linkProblem
import com.mochyy.mochymusic.ui.utils.AppLook
import com.mochyy.mochymusic.utils.dataStore
import dagger.hilt.android.lifecycle.HiltViewModel
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import javax.inject.Inject

/** [problem] is why it couldn't be fetched, in words people can act on */
data class PearState(val here: Boolean = false, val on: Boolean = false, val busy: Boolean = false, val problem: String? = null)

@HiltViewModel
class PearLookViewModel @Inject constructor(
    @ApplicationContext private val context: Context,
    private val registry: ModuleRegistry,
    private val modules: SourceModules,
) : ViewModel() {

    private val fetching = MutableStateFlow(PearState())

    val state: StateFlow<PearState> = combine(registry.entries, fetching) { entries, now ->
        val entry = entries.firstOrNull { it.id == ModuleId }
        now.copy(here = entry != null, on = entry?.enabled == true)
    }.stateIn(viewModelScope, SharingStarted.Eagerly, PearState())

    /** switches it on, fetching it first when it isn't on the phone yet */
    fun use() {
        if (fetching.value.busy || state.value.on) return
        fetching.value = PearState(busy = true)
        viewModelScope.launch {
            val problem = if (registry.module(ModuleId) != null) null else fetch()
            if (problem == null) modules.setEnabled(ModuleId, true)
            fetching.value = PearState(problem = problem)
        }
    }

    /** back to one of the app's own looks */
    fun leaveFor(simple: Boolean) {
        if (fetching.value.busy) return
        viewModelScope.launch {
            if (state.value.on) {
                modules.setEnabled(ModuleId, false)
                // the player it replaced is handed back first, so the look picked here starts from the person's own
                withTimeoutOrNull(3000) { context.dataStore.data.first { it[PlayerStyleKey] != PlayerStyle.MODULE.name } }
            }
            AppLook.setAll(context, simple)
        }
    }

    // null once it's in, else what went wrong
    private suspend fun fetch(): String? = withContext(Dispatchers.IO) {
        val found = runCatching { registry.check(Release) }.getOrDefault(ModuleRegistry.LinkCheck.Unreachable)
        // anything but a look with no code and no service of its own isn't what this button is for
        val safe = found is ModuleRegistry.LinkCheck.Ready && found.code == null && found.base == null
        val added = if (found is ModuleRegistry.LinkCheck.Ready && safe && registry.idOf(found) == ModuleId) {
            runCatching { registry.install(found) }.getOrNull()
        } else null
        if (added != null) null
        else linkProblem(context, found) ?: linkProblem(context, ModuleRegistry.LinkCheck.NotAModule)
    }

    companion object {
        const val ModuleId = "local.cupertino"
        const val Page = "https://github.com/realidkroo/pearmochy"
        const val Maker = "realidkroo"

        // the release this app was tested with; a newer one is offered on the module's own page
        const val Release = "$Page/releases/tag/v2.3.2"
    }
}
