package io.agora.scene.common.constant

import com.google.gson.annotations.SerializedName
import io.agora.scene.common.net.ApiManager
import io.agora.scene.common.net.ToolboxUrl

data class EnvConfig(
    @SerializedName("env_name")
    var envName: String = "",
    @SerializedName("toolbox_server_host")
    var toolboxServerHost: String = "",
    @SerializedName("rtc_app_id")
    var rtcAppId: String = "",
    @SerializedName("rtc_app_certificate")
    var rtcAppCertificate: String = ""
)

object ServerConfig {

    private const val CONVOAI_REPORT_PROD = "https://conversational-ai.shengwang.cn/"
    private const val CONVOAI_REPORT_STAGING = "https://staging-convoai-cn.sh3.agoralab.co/"
    private const val CONVOAI_REPORT_DEV = "https://dev-convoai-cn.sh3.agoralab.co/"
    private const val CONVOAI_REPORT_TESTING = "https://testing-convoai-cn.sh3.agoralab.co/"

    @JvmStatic
    val termsOfServicesUrl: String
        get() {
            return "https://conversational-ai.shengwang.cn/terms/service/"
        }

    @JvmStatic
    val privacyPolicyUrl: String
        get() {
            return "https://conversational-ai.shengwang.cn/terms/privacy/"
        }

    @JvmStatic
    val thirdPartyUrl: String
        get() {
            return "https://conversational-ai.shengwang.cn/terms/privacy/sdk"
        }

    @JvmStatic
    val filingNoRecordQueryUrl: String
        get() {
            return "https://beian.miit.gov.cn/#/Integrated/recordQuery"
        }

    @JvmStatic
    val personalDataUrl: String
        get() {
            return if (toolBoxUrl.contains("service.apprtc.cn")) {
                "https://fullapp.oss-cn-beijing.aliyuncs.com/convoai/personal_info/ConvoAI/index.html"
            } else {
                "https://fullapp.oss-cn-beijing.aliyuncs.com/convoai/personal_info/manifest-dev/ConvoAI/index.html"
            }
        }

    @JvmStatic
    val ssoProfileUrl: String
        get() {
            return "https://sso.shengwang.cn/profile"
        }

    @JvmStatic
    val convoAiReportBaseUrl: String
        get() {
            return when {
                toolBoxUrl.contains("test") -> CONVOAI_REPORT_TESTING
                toolBoxUrl.contains("staging") -> CONVOAI_REPORT_STAGING
                toolBoxUrl.contains("dev") -> CONVOAI_REPORT_DEV
                else -> CONVOAI_REPORT_PROD
            }
        }

    @JvmStatic
    fun getConvoAiReportUrl(agentId: String): String {
        return "${convoAiReportBaseUrl.trimEnd('/')}/reports/$agentId"
    }

    @JvmStatic
    var appVersionName: String = ""
        private set

    @JvmStatic
    var appVersionCode: Int = 0
        private set

    @JvmStatic
    var envName: String = ""
        private set

    @JvmStatic
    var toolBoxUrl: String = ""
        private set

    fun toolboxRequestUrl(path: String): String = ToolboxUrl.join(toolBoxUrl, path)

    @JvmStatic
    val serviceVersion = "v5"

    @JvmStatic
    val rtcAppId: String
        get() = temporaryRtcAppId ?: baseRtcAppId

    @JvmStatic
    val rtcAppCert: String
        get() = if (temporaryRtcAppId == null) baseRtcAppCert else temporaryRtcAppCert

    @JvmStatic
    var labTestingVid: String = ""
        private set

    private val buildEnvConfig: EnvConfig = EnvConfig()
    private var baseRtcAppId: String = ""
    private var baseRtcAppCert: String = ""
    private var temporaryRtcAppId: String? = null
    private var temporaryRtcAppCert: String = ""

    val isBuildEnv: Boolean get() = buildEnvConfig.toolboxServerHost == toolBoxUrl

    fun initBuildConfig(
        toolboxHost: String,
        rtcAppId: String,
        rtcAppCert: String,
        appVersionName: String,
        appVersionCode: Int
    ) {
        this.appVersionName = appVersionName
        this.appVersionCode = appVersionCode
        buildEnvConfig.apply {
            this.toolboxServerHost = toolboxHost
            this.rtcAppId = rtcAppId
            this.rtcAppCertificate = rtcAppCert
        }
        reset()
    }

    fun detectEnvName(config: List<EnvConfig>) {
        if (buildEnvConfig.envName.isEmpty()) {
            config.find {
                it.toolboxServerHost == buildEnvConfig.toolboxServerHost && it.rtcAppId == buildEnvConfig.rtcAppId
            }?.envName?.also {
                buildEnvConfig.envName = it
                val isSameEnv = buildEnvConfig.toolboxServerHost == toolBoxUrl &&
                        buildEnvConfig.rtcAppId == baseRtcAppId
                if (isSameEnv){
                    envName = it
                }
            }
        }
    }

    fun updateDebugConfig(debugConfig: EnvConfig) {
        this.envName = debugConfig.envName
        this.toolBoxUrl = debugConfig.toolboxServerHost
        this.baseRtcAppId = debugConfig.rtcAppId
        this.baseRtcAppCert = debugConfig.rtcAppCertificate
        updateTemporaryRtcConfig(null)
        ApiManager.setBaseURL(toolBoxUrl)
    }

    fun updateLabTestingConfig(appId: String, vid: String) {
        this.baseRtcAppId = appId
        this.labTestingVid = vid
        updateTemporaryRtcConfig(null)
    }

    fun updateTemporaryRtcConfig(appId: String?, appCert: String = "") {
        temporaryRtcAppId = appId?.takeIf { it.isNotEmpty() }
        temporaryRtcAppCert = if (temporaryRtcAppId == null) "" else appCert
    }

    fun reset() {
        envName = buildEnvConfig.envName
        toolBoxUrl = buildEnvConfig.toolboxServerHost
        baseRtcAppId = buildEnvConfig.rtcAppId
        baseRtcAppCert = buildEnvConfig.rtcAppCertificate
        updateTemporaryRtcConfig(null)
        ApiManager.setBaseURL(toolBoxUrl)
    }
}
