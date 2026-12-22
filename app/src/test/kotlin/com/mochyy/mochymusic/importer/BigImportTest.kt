package com.mochyy.mochymusic.importer

import com.mochyy.mochymusic.module.catalog.CatalogArtistRef
import com.mochyy.mochymusic.module.catalog.SongItem
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

/** a big import has to outlast youtube turning it away, and being closed halfway */
class BigImportTest {
    @get:Rule val folder = TemporaryFolder()

    private var clock = 0L
    private val rests = mutableListOf<Int>()
    private val pace = ImportPace(now = { clock }, sleep = { clock += it }, onRest = { rests += it })

    private fun fail(times: Int) = repeat(times) { pace.failed() }

    @Test
    fun restsOnlyWhenNothingGetsThrough() = runBlocking {
        fail(3)
        pace.succeeded()
        fail(3)
        assertEquals(emptyList<Int>(), rests)
        fail(1)
        assertEquals(listOf(15), rests)
        // ones already on their way don't add another
        fail(3)
        assertEquals(listOf(15), rests)
        pace.turn()
        assertEquals(15_000L, clock)
    }

    @Test
    fun goesGentlerAfterARest() = runBlocking {
        fail(4)
        pace.turn()
        val first = clock
        pace.turn()
        assertEquals(first + 250, clock)
    }

    @Test
    fun givesUpAfterEveryRestFailed() = runBlocking {
        ImportPace.RESTS.forEach { _ -> fail(4); pace.turn() }
        assertEquals(ImportPace.RESTS, rests)
        fail(3)
        assertThrows(ImportStalledException::class.java) { fail(1) }
        Unit
    }

    @Test
    fun songsFoundOutliveTheApp() {
        val file = folder.newFile()
        val track = ImportedTrack(title = "Yesterday", artist = "The Beatles", album = null, durationMs = 125_000, sourceId = "spotify:track:1")
        val song = SongItem(id = "abc", title = "Yesterday", artists = listOf(CatalogArtistRef(name = "The Beatles", id = "UC1")), duration = 125, thumbnail = "t")
        ImportFound(file) { 0 }.add(track, song)
        // closed in the middle of writing the next one
        file.appendText("{\"key\":\"half")
        assertEquals(song, ImportFound(file) { 1000 }.get(track))
        assertNull(ImportFound(file) { 1000 }.get(track.copy(sourceId = "spotify:track:2")))
        // and forgotten after two weeks
        assertNull(ImportFound(file) { 15L * 24 * 60 * 60 * 1000 }.get(track))
    }
}
