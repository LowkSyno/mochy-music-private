package com.mochyy.mochymusic.ui.utils

import com.mochyy.mochymusic.utils.ImageRetry
import org.junit.Assert.assertEquals
import org.junit.Test

class YouTubeUtilsResizeTest {

    @Test
    fun `i_ytimg_com uses maxresdefault at 800px and 500px without downgrading to letterboxed hqdefault`() {
        val hq = "https://i.ytimg.com/vi/abc12345678/hqdefault.jpg"
        assertEquals("https://i.ytimg.com/vi/abc12345678/maxresdefault.jpg", hq.resize(800, 800))
        assertEquals("https://i.ytimg.com/vi/abc12345678/maxresdefault.jpg", hq.resize(500, 500))
        assertEquals("https://i.ytimg.com/vi/abc12345678/hqdefault.jpg", hq.resize(300, 300))
    }

    @Test
    fun `i_ytimg_com preserves webp extension and upgrades hq720`() {
        val webp = "https://i.ytimg.com/vi_webp/abc12345678/hq720.webp"
        assertEquals("https://i.ytimg.com/vi_webp/abc12345678/maxresdefault.webp", webp.resize(800, 800))
    }

    @Test
    fun `i_ytimg_com preserves query-signed sqp thumbnails untouched`() {
        val signed = "https://i.ytimg.com/vi/abc12345678/hqdefault.jpg?sqp=-oaymwEcCNACELwBSFXyq4qpAw4IARUAAIhCGAFwAcABBg==&rs=AOn4CLTest"
        assertEquals(signed, signed.resize(800, 800))
    }

    @Test
    fun `googleusercontent uses center crop flag instead of smart crop`() {
        val url = "https://lh3.googleusercontent.com/some-art-id=w120-h120-l90-rj"
        assertEquals("https://lh3.googleusercontent.com/some-art-id=w800-h800-c-l90-rj", url.resize(800, 800))

        val bare = "https://lh3.googleusercontent.com/some-art-id"
        assertEquals("https://lh3.googleusercontent.com/some-art-id=w544-h544-c-l90-rj", bare.resize(544, 544))
    }

    @Test
    fun `ytimg 404 fallback steps down from maxresdefault to hq720 then hqdefault`() {
        val fallbacks = ImageRetry.ytimgFallbacks("https://i.ytimg.com/vi/abc12345678/maxresdefault.jpg")
        assertEquals(
            listOf(
                "https://i.ytimg.com/vi/abc12345678/hq720.jpg",
                "https://i.ytimg.com/vi/abc12345678/hqdefault.jpg",
            ),
            fallbacks,
        )
    }

    @Test
    fun `the sharpest cover drops youtube's signature and asks apple for the size`() {
        assertEquals("https://i.ytimg.com/vi/abc/maxresdefault.jpg", "https://i.ytimg.com/vi/abc/hq720.jpg?sqp=xx&rs=yy".sharpestCover(1600))
        assertEquals("https://is1-ssl.mzstatic.com/image/thumb/a/b.jpg/1600x1600bb.jpg", "https://is1-ssl.mzstatic.com/image/thumb/a/b.jpg/600x600bb.jpg".sharpestCover(1600))
        assertEquals("https://lh3.googleusercontent.com/x=w1600-h1600-c-l90-rj", "https://lh3.googleusercontent.com/x=w120-h120-l90-rj".sharpestCover(1600))
        assertEquals("content://covers/1", "content://covers/1".sharpestCover(1600))
    }
}
