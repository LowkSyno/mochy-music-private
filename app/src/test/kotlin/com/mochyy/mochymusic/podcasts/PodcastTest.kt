// PodcastTest.kt

package com.mochyy.mochymusic.podcasts

import com.mochyy.mochymusic.lyrics.LyricsUtils
import com.mochyy.mochymusic.module.catalog.CaptionCue
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PodcastTest {
    // trimmed from what youtube music answers, same nesting, fewer keys
    private val searchJson = """
        {"contents":{"tabbedSearchResultsRenderer":{"tabs":[{"tabRenderer":{"content":{"sectionListRenderer":{"contents":[
          {"musicShelfRenderer":{"contents":[
            {"musicResponsiveListItemRenderer":{
              "thumbnail":{"musicThumbnailRenderer":{"thumbnail":{"thumbnails":[{"url":"https://i.ytimg.com/small.jpg"},{"url":"https://i.ytimg.com/big.jpg"}]}}},
              "flexColumns":[
                {"musicResponsiveListItemFlexColumnRenderer":{"text":{"runs":[{"text":"Brain Talk"}]}}},
                {"musicResponsiveListItemFlexColumnRenderer":{"text":{"runs":[{"text":"Podcast"},{"text":" • "},{"text":"Dr. Host"}]}}}
              ],
              "navigationEndpoint":{"browseEndpoint":{"browseId":"MPSPPLabc"}}}},
            {"musicResponsiveListItemRenderer":{
              "flexColumns":[{"musicResponsiveListItemFlexColumnRenderer":{"text":{"runs":[{"text":"Some Song"}]}}}],
              "navigationEndpoint":{"browseEndpoint":{"browseId":"MPREb_album"}}}}
          ],"continuations":[{"nextContinuationData":{"continuation":"MORE1"}}]}}
        ]}}}}]}}}
    """.trimIndent()

    private val showJson = """
        {"contents":{"twoColumnBrowseResultsRenderer":{
          "tabs":[{"tabRenderer":{"content":{"sectionListRenderer":{"contents":[{"musicResponsiveHeaderRenderer":{
            "title":{"runs":[{"text":"Brain Talk"}]},
            "straplineTextOne":{"runs":[{"text":"Dr. Host"}]},
            "thumbnail":{"musicThumbnailRenderer":{"thumbnail":{"thumbnails":[{"url":"https://i.ytimg.com/cover60.jpg"},{"url":"https://i.ytimg.com/cover544.jpg"}]}}},
            "description":{"musicDescriptionShelfRenderer":{"header":{"runs":[{"text":"Brain Talk"}]},"description":{"runs":[{"text":"All about brains."}]}}}
          }}]}}}}],
          "secondaryContents":{"sectionListRenderer":{"contents":[{"musicShelfRenderer":{"contents":[
            {"musicMultiRowListItemRenderer":{
              "thumbnail":{"musicThumbnailRenderer":{"thumbnail":{"thumbnails":[{"url":"https://i.ytimg.com/vi/ep1/hq720.jpg"}]}}},
              "title":{"runs":[{"text":"Sleep, explained"}]},
              "subtitle":{"runs":[{"text":"94K views"},{"text":" • "},{"text":"1d ago"}]},
              "description":{"runs":[{"text":"Why we sleep."}]},
              "onTap":{"watchEndpoint":{"videoId":"ep1"}},
              "playbackProgress":{"musicPlaybackProgressRenderer":{"durationText":{"runs":[{"text":" • "},{"text":"1 hr 5 min"}]}}}}},
            {"musicMultiRowListItemRenderer":{
              "title":{"runs":[{"text":"Focus"}]},
              "subtitle":{"runs":[{"text":"Nov 3, 2025"}]},
              "onTap":{"watchEndpoint":{"videoId":"ep2"}},
              "playbackProgress":{"musicPlaybackProgressRenderer":{"durationText":{"runs":[{"text":"35 min"}]}}}}}
          ],"continuations":[{"nextContinuationData":{"continuation":"EPS2"}}]}}]}}
        }}}
    """.trimIndent()

    private fun parse(text: String) = Json.parseToJsonElement(text)

    @Test
    fun searchKeepsOnlyShows() {
        val page = PodcastParse.search(parse(searchJson))
        assertEquals(1, page.shows.size)
        val show = page.shows.single()
        assertEquals("MPSPPLabc", show.id)
        assertEquals("Brain Talk", show.title)
        assertEquals("Dr. Host", show.author)
        assertEquals("https://i.ytimg.com/big.jpg", show.thumbnail)
        assertEquals("MORE1", page.continuation)
    }

    @Test
    fun showPageReadsHeaderAndEpisodes() {
        val page = PodcastParse.showPage("MPSPPLabc", parse(showJson))
        assertNotNull(page)
        page!!
        assertEquals("Brain Talk", page.show.title)
        assertEquals("Dr. Host", page.show.author)
        assertEquals("https://i.ytimg.com/cover544.jpg", page.show.thumbnail)
        assertEquals("All about brains.", page.description)
        assertEquals(listOf("ep1", "ep2"), page.episodes.map { it.videoId })
        assertEquals("1d ago", page.episodes[0].date)
        assertEquals("Nov 3, 2025", page.episodes[1].date)
        assertEquals(3900, page.episodes[0].durationSec)
        assertEquals(2100, page.episodes[1].durationSec)
        assertEquals("EPS2", page.continuation)
    }

    @Test
    fun notAShowPageIsNull() {
        assertNull(PodcastParse.showPage("x", parse("""{"contents":{}}""")))
    }

    @Test
    fun durations() {
        assertEquals(35 * 60, PodcastParse.durationSeconds("35 min"))
        assertEquals(2 * 3600, PodcastParse.durationSeconds("2 hr"))
        assertEquals(58, PodcastParse.durationSeconds("58 sec"))
        assertEquals(3723, PodcastParse.durationSeconds("1:02:03"))
        assertEquals(125, PodcastParse.durationSeconds("2:05"))
        assertNull(PodcastParse.durationSeconds("Played"))
        assertNull(PodcastParse.durationSeconds(null))
    }

    @Test
    fun ninetyFivePercentCountsAsPlayed() {
        val start = Podcasts.Episode(id = "e", durationMs = 100_000)
        val mid = Podcasts.withProgress(start, 50_000, 0, now = 1)
        assertFalse(mid.played)
        assertEquals(50_000, mid.positionMs)
        val end = Podcasts.withProgress(mid, 95_000, 100_000, now = 2)
        assertTrue(end.played)
        assertEquals(1f, end.progress)
        // a tiny move isn't worth a write
        assertTrue(Podcasts.withProgress(mid, 50_400, 0, now = 3) === mid)
    }

    @Test
    fun speedPillCycles() {
        assertEquals(1.25f, Podcasts.nextSpeed(1f))
        assertEquals(1.5f, Podcasts.nextSpeed(1.25f))
        assertEquals(2f, Podcasts.nextSpeed(1.5f))
        assertEquals(1f, Podcasts.nextSpeed(2f))
        // a speed off the pill goes back to the start
        assertEquals(1f, Podcasts.nextSpeed(1.75f))
    }

    @Test
    fun resumesOnlyWhenItMatters() {
        val base = Podcasts.Episode(id = "e", durationMs = 3_600_000)
        assertNull(PodcastPlayback.resumePoint(base.copy(positionMs = 5_000)))
        assertNull(PodcastPlayback.resumePoint(base.copy(positionMs = 1_000_000, played = true)))
        assertNull(PodcastPlayback.resumePoint(base.copy(positionMs = 3_590_000)))
        assertEquals(997_000L, PodcastPlayback.resumePoint(base.copy(positionMs = 1_000_000)))
    }

    @Test
    fun transcriptLinesGlueCaptionPieces() {
        val cues = listOf(
            CaptionCue(0, 900, "so today we're"),
            CaptionCue(900, 1_800, "talking about sleep."),
            CaptionCue(1_800, 2_600, "[Music]"),
            CaptionCue(6_000, 7_000, "after a long pause"),
            CaptionCue(7_000, 8_000, "a new line starts"),
        )
        val lines = PodcastTranscript.lines(cues)
        assertEquals(listOf(0L to "so today we're talking about sleep.", 6_000L to "after a long pause a new line starts"), lines)
    }

    @Test
    fun longEpisodesKeepTheirTimesThroughTheLyricsReader() {
        val at = (125 * 60 + 7) * 1000L + 340
        assertEquals("125:07.34", PodcastTranscript.stamp(at))
        val lrc = PodcastTranscript.toLrc(listOf(1_500L to "hello there", at to "two hours in"))
        val parsed = LyricsUtils.parseLyrics(lrc)
        assertEquals(listOf(1_500L, at), parsed.map { it.time })
    }

    @Test
    fun chaptersComeFromTheDescriptionsTimestamps() {
        val description = """
            Today we talk about sleep.

            00:00:00 Meditation
            00:01:08 - Brief history of sleep
            (12:30) Why naps work
            1:02:03 | Wrapping up

            Sponsors:
            0:00 Ad read
            0:45 Another ad
        """.trimIndent()
        val chapters = PodcastParse.chapters(description)
        assertEquals(
            listOf(
                Chapter(0, "Meditation"),
                Chapter(68_000, "Brief history of sleep"),
                Chapter(750_000, "Why naps work"),
                Chapter(3_723_000, "Wrapping up"),
            ),
            chapters,
        )
        // one timestamp, or a list that doesn't start at the top, isn't chapters
        assertTrue(PodcastParse.chapters("05:00 the good bit").isEmpty())
        assertTrue(PodcastParse.chapters("02:00 one\n05:00 two").isEmpty())
        assertTrue(PodcastParse.chapters(null).isEmpty())
    }

    @Test
    fun episodeAgesReadLikeYoutubeWritesThem() {
        val today = java.time.LocalDate.of(2026, 12, 12)
        assertEquals(0, PodcastParse.ageDays("5 minutes ago", today))
        assertEquals(0, PodcastParse.ageDays("3h ago", today))
        assertEquals(1, PodcastParse.ageDays("1d ago", today))
        assertEquals(1, PodcastParse.ageDays("Yesterday", today))
        assertEquals(14, PodcastParse.ageDays("2 weeks ago", today))
        assertEquals(90, PodcastParse.ageDays("3mo ago", today))
        assertEquals(60, PodcastParse.ageDays("2 months ago", today))
        assertEquals(9, PodcastParse.ageDays("Dec 3, 2026", today))
        assertEquals(39, PodcastParse.ageDays("Nov 3, 2026", today))
        assertNull(PodcastParse.ageDays("", today))
        assertNull(PodcastParse.ageDays(null, today))
    }

    @Test
    fun homeRowsPickHalfHeardAndUnplayedNewEpisodes() {
        val now = 10_000_000_000L
        val show = PodcastShow("MPSPshow", "Show")
        val data = Podcasts.Data(
            follows = listOf(show),
            episodes = mapOf(
                "half" to Podcasts.Episode("half", durationMs = 3_600_000, positionMs = 600_000, lastPlayedAt = now - 10),
                "older" to Podcasts.Episode("older", durationMs = 3_600_000, positionMs = 60_000, lastPlayedAt = now - 99),
                "barely" to Podcasts.Episode("barely", durationMs = 3_600_000, positionMs = 5_000),
                "done" to Podcasts.Episode("done", durationMs = 3_600_000, positionMs = 3_500_000, played = true),
            ),
            fresh = mapOf(
                show.id to listOf(
                    Podcasts.Fresh("brand_new", show.id, "Brand new", publishedAt = now - 86_400_000),
                    Podcasts.Fresh("done", show.id, "Already heard", publishedAt = now - 2 * 86_400_000),
                    Podcasts.Fresh("old", show.id, "Old one", publishedAt = now - 30L * 86_400_000),
                ),
            ),
        )
        assertEquals(listOf("half", "older"), Podcasts.continueListening(data).map { it.id })
        assertEquals(listOf("brand_new", "old"), Podcasts.newEpisodes(data).map { it.second.id })
        assertTrue(Podcasts.isNew(data.fresh.getValue(show.id)[0], now))
        assertFalse(Podcasts.isNew(data.fresh.getValue(show.id)[2], now))
        assertTrue(Podcasts.hasNew(data, show.id, now))
    }
}
