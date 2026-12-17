package io.agora.scene.convoai.api

import io.agora.scene.common.net.ToolboxUrl
import okhttp3.ResponseBody
import org.junit.Assert.assertEquals
import org.junit.Test
import retrofit2.Call
import retrofit2.Retrofit
import retrofit2.http.GET

class ToolboxUrlTest {
    @Test
    fun `joins production and root hosts with one separator`() {
        for (baseUrl in baseUrls) {
            for (baseSuffix in listOf("", "/", "//")) {
                for (pathPrefix in listOf("", "/", "//")) {
                    val path = "v2/convoai/token/generate"
                    assertEquals("$baseUrl/$path", ToolboxUrl.join(baseUrl + baseSuffix, pathPrefix + path))
                }
            }
        }
    }

    @Test
    fun `leaves endpoint query unchanged`() {
        val path = "convoai/v5/customPresets/search?key=a//b&other=%2F%2F"
        val baseUrl = baseUrls.first()
        assertEquals("$baseUrl/$path", ToolboxUrl.join("$baseUrl/", "/$path"))
    }

    @Test
    fun `retrofit relative endpoint retains the toolbox prefix`() {
        for (baseUrl in baseUrls) {
            for (suffix in listOf("", "/", "//")) {
                val endpoint = Retrofit.Builder()
                    .baseUrl(ToolboxUrl.join(baseUrl + suffix))
                    .build()
                    .create(SsoApi::class.java)
                assertEquals("$baseUrl/v1/convoai/sso/userInfo", endpoint.userInfo().request().url.toString())
            }
        }
    }

    interface SsoApi {
        @GET("v1/convoai/sso/userInfo")
        fun userInfo(): Call<ResponseBody>
    }

    private val baseUrls = listOf(
        "https://service.apprtc.cn/toolbox",
        "https://service.agora.io/toolbox-global",
        "https://toolbox-dev.example.com"
    )
}
