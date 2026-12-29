package com.mochyy.mochymusic.utils

import com.mochyy.mochymusic.backend.NoPackAnswerException
import com.mochyy.mochymusic.utils.StandIns.Refusal
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.IOException
import java.net.SocketTimeoutException

class StandInsTest {
    private fun refusal(said: String) = StandIns.refusalOf(IOException("wrapped", IOException(said)))

    @Test
    fun `youtube's own words say why a song is refused`() {
        assertEquals(Refusal.Country, refusal("The uploader has not made this video available in your country"))
        assertEquals(Refusal.Country, refusal("Video unavailable. This video is not available in your country."))
        assertEquals(Refusal.BotCheck, refusal("Sign in to confirm you're not a bot"))
        assertEquals(Refusal.Gone, refusal("This video is no longer available"))
        assertEquals(Refusal.Gone, refusal("This video is only available to Music Premium members"))
        assertEquals(Refusal.Gone, refusal("Sign in to confirm your age"))
        assertEquals(Refusal.NoAnswer, StandIns.refusalOf(NoPackAnswerException()))
    }

    @Test
    fun `a bad connection isn't a blocked song`() {
        assertEquals(Refusal.Other, StandIns.refusalOf(SocketTimeoutException("timeout")))
        assertEquals(Refusal.Other, refusal("HTTP 500"))
        assertEquals(Refusal.Other, StandIns.refusalOf(IOException()))
    }
}
