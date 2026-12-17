package io.agora.scene.common.net

object ToolboxUrl {
    // Keep the configured path prefix and normalize only the join boundary.
    fun join(baseUrl: String, path: String = ""): String =
        "${baseUrl.trimEnd('/')}/${path.trimStart('/')}"
}
