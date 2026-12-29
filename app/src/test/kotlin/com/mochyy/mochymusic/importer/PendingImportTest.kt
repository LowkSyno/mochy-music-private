package com.mochyy.mochymusic.importer

import com.mochyy.mochymusic.module.catalog.CatalogArtistRef
import com.mochyy.mochymusic.module.catalog.SongItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class PendingImportTest {
    @get:Rule val folder = TemporaryFolder()

    private val song = SongItem(id = "abc", title = "Song", artists = listOf(CatalogArtistRef("Someone", null)), thumbnail = "t")
    private val parsed = ParsedImport(
        likedSongs = List(2000) { ImportedTrack("Song $it", "Artist", "Album", durationMs = 1000L * it, sourceId = "spotify:track:$it") },
        playlists = mapOf("Trini \"bad\" mix" to listOf(ImportedTrack("Song", "Someone", null, ytItem = song))),
        provider = ImportSource.SPOTIFY,
        playlistOrigins = mapOf("Trini \"bad\" mix" to PlaylistOrigin("id", "https://example.com", PlaylistAuthor("Someone"))),
    )

    @Test fun comesBackWhole() {
        val file = File(folder.root, "p.json")
        PendingImport(file).save(SavedImport(parsed, ImportOptions(true), startedAt = 1_000, sessionId = 7))
        val back = PendingImport(file, now = { 2_000 }).next()!!
        assertEquals(parsed, back.parsed)
        assertEquals(ImportOptions(true), back.options)
        assertEquals(7L, back.sessionId)
        assertEquals(1, back.tries)
    }

    @Test fun givesUpInTheEnd() {
        val file = File(folder.root, "p.json")
        val pending = PendingImport(file, now = { 2_000 })
        pending.save(SavedImport(parsed, ImportOptions(), startedAt = 1_000))
        repeat(PendingImport.MOST_TRIES) { assertEquals(it + 1, pending.next()!!.tries) }
        assertNull(pending.next())
        assertFalse(pending.exists)
    }

    @Test fun oldOrBrokenOnesAreForgotten() {
        val file = File(folder.root, "p.json")
        val late = PendingImport(file, now = { 10L * 24 * 60 * 60 * 1000 })
        late.save(SavedImport(parsed, ImportOptions(), startedAt = 0))
        assertNull(late.next())
        file.writeText("{\"parsed\":")
        assertNull(late.next())
        assertFalse(late.exists)
    }
}
