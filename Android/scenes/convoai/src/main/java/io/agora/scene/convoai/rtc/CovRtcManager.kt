package io.agora.scene.convoai.rtc

import io.agora.mediaplayer.IMediaPlayer
import io.agora.rtc2.ChannelMediaOptions
import io.agora.rtc2.Constants
import io.agora.rtc2.Constants.CLIENT_ROLE_BROADCASTER
import io.agora.rtc2.Constants.ERR_OK
import io.agora.rtc2.IRtcEngineEventHandler
import io.agora.rtc2.RtcEngine
import io.agora.rtc2.RtcEngineConfig
import io.agora.rtc2.RtcEngineEx
import io.agora.rtc2.video.CameraCapturerConfiguration
import io.agora.rtc2.video.VideoCanvas
import io.agora.scene.common.AgentApp
import io.agora.scene.common.constant.ServerConfig
import io.agora.scene.convoai.CovLogger

internal object OnDeviceAins {
    fun resolve(isDebugMode: Boolean, debugEnabled: Boolean): Boolean =
        isDebugMode && debugEnabled

    fun rtcParameter(enabled: Boolean): String =
        "{\"che.audio.sf.enabled\":$enabled}"

    fun parametersWithOverride(parameter: String, enabled: Boolean): List<String> =
        listOf(parameter, rtcParameter(enabled))
}

internal class OnDeviceAinsController(
    private val parameterWriter: (String) -> Unit
) {
    private var isEnabled = false

    fun loadAudioSettings(enabled: Boolean, loadAudioSettings: () -> Unit) {
        isEnabled = enabled
        loadAudioSettings()
        reapply()
    }

    fun setEnabled(enabled: Boolean) {
        isEnabled = enabled
        reapply()
    }

    fun setParameter(parameter: String) {
        OnDeviceAins.parametersWithOverride(parameter, isEnabled).forEach(parameterWriter)
    }

    fun reapply() {
        parameterWriter(OnDeviceAins.rtcParameter(isEnabled))
    }

    fun reset() {
        isEnabled = false
    }
}

object CovRtcManager {

    private const val TAG = "CovAgoraManager"

    private var rtcEngine: RtcEngineEx? = null

    private var mediaPlayer: IMediaPlayer? = null

    private val onDeviceAins = OnDeviceAinsController(::setRawParameter)

    // create rtc engine
    fun createRtcEngine(rtcCallback: IRtcEngineEventHandler): RtcEngineEx {
        val config = RtcEngineConfig()
        config.mContext = AgentApp.instance()
        config.mAppId = ServerConfig.rtcAppId
        config.mChannelProfile = Constants.CHANNEL_PROFILE_LIVE_BROADCASTING
        config.mAudioScenario = Constants.AUDIO_SCENARIO_DEFAULT
        config.mEventHandler = rtcCallback
        try {
            rtcEngine = (RtcEngine.create(config) as RtcEngineEx).apply {
                enableVideo()
                // load extension provider for AI-QoS
                loadExtensionProvider("agora_ai_echo_cancellation_extension")
                loadExtensionProvider("agora_ai_noise_suppression_extension")
            }
            CovLogger.d(TAG, "createRtcEngine success")
        } catch (e: Exception) {
            CovLogger.e(TAG, "createRtcEngine error: $e")
        }
        CovLogger.d(TAG, "current sdk version: ${RtcEngine.getSdkVersion()}")
        return rtcEngine!!
    }

    // create media player
    fun createMediaPlayer(): IMediaPlayer {
        try {
            mediaPlayer = rtcEngine?.createMediaPlayer()
        } catch (e: Exception) {
            CovLogger.e(TAG, "createMediaPlayer error: $e")
        }
        return mediaPlayer!!
    }

    private val channelOptions = ChannelMediaOptions()

    // join rtc channel
    fun joinChannel(rtcToken: String, channelName: String, uid: Int) {
        CovLogger.d(TAG, "joinChannel channelName: $channelName, localUid: $uid")
        // Calling this API enables the onAudioVolumeIndication callback to report volume values,
        // which can be used to drive microphone volume animation rendering
        // If you don't need this feature, you can skip this setting
        rtcEngine?.enableAudioVolumeIndication(100, 3, true)
        rtcEngine?.setCameraCapturerConfiguration(CameraCapturerConfiguration(CameraCapturerConfiguration.CAMERA_DIRECTION.CAMERA_REAR))

        // Audio pre-dump is enabled by default in demo, you don't need to set this in your app
        rtcEngine?.setParameters("{\"che.audio.enable.predump\":{\"enable\":\"true\",\"duration\":\"60\"}}")

        // RTC SDK 4.6.4 regressed audio PTS. Disable PTS estimate pass-through until the SDK fix ships.
        rtcEngine?.setParameters("{\"che.audio.enable_pts_pass_through\":false}")

        // join rtc channel
        channelOptions.apply {
            clientRoleType = CLIENT_ROLE_BROADCASTER
            publishMicrophoneTrack = true
            publishCameraTrack = false
            autoSubscribeAudio = true
            autoSubscribeVideo = true
        }
        // POC: Enable Convo AI playout feedback before joining RTC.
        val playoutFeedbackResult = rtcEngine?.setParameters("{\"rtc.audio.enable_convo_ai_playout_feedback\":true}")
        CovLogger.d(TAG, "Set Convo AI playout feedback before join: ret=$playoutFeedbackResult")
        val ret = rtcEngine?.joinChannel(rtcToken, channelName, uid, channelOptions)
        CovLogger.d(TAG, "Joining RTC channel: $channelName, uid: $uid")
        if (ret == ERR_OK) {
            CovLogger.d(TAG, "Join RTC room success")
        } else {
            CovLogger.e(TAG, "Join RTC room failed, ret: $ret")
        }
    }

    fun setParameter(parameter: String) {
        onDeviceAins.setParameter(parameter)
    }

    fun loadAudioSettings(enabled: Boolean, loadAudioSettings: () -> Unit) {
        onDeviceAins.loadAudioSettings(enabled, loadAudioSettings)
    }

    fun setAinsEnabled(enabled: Boolean) {
        CovLogger.d(TAG, "setAinsEnabled $enabled")
        onDeviceAins.setEnabled(enabled)
    }

    fun reapplyAins() {
        onDeviceAins.reapply()
    }

    private fun setRawParameter(parameter: String) {
        CovLogger.d(TAG, "setParameter $parameter")
        rtcEngine?.setParameters(parameter)
    }

    // leave rtc channel
    fun leaveChannel() {
        CovLogger.d(TAG, "leaveChannel")
        rtcEngine?.leaveChannel()
    }

    // renew rtc token
    fun renewRtcToken(value: String) {
        CovLogger.d(TAG, "renewRtcToken")
        rtcEngine?.renewToken(value)
    }

    // open or close microphone
    fun muteLocalAudio(mute: Boolean) {
        CovLogger.d(TAG, "muteLocalAudio $mute")
        rtcEngine?.adjustRecordingSignalVolume(if (mute) 0 else 100)
    }

    // mute remote audio
    fun muteRemoteAudio(uid: Int, mute: Boolean) {
        CovLogger.d(TAG, "muteRemoteAudio $uid $mute")
        rtcEngine?.muteRemoteAudioStream(uid, mute)
    }


    // setup local video
    fun setupLocalVideo(videoCanvas: VideoCanvas) {
        rtcEngine?.setupLocalVideo(videoCanvas)
    }

    // setup remote video
    fun setupRemoteVideo(videoCanvas: VideoCanvas) {
        rtcEngine?.setupRemoteVideo(videoCanvas)
    }

    // publish camera track
    fun publishCameraTrack(publish: Boolean) {
        CovLogger.d(TAG, "publishCameraTrack $publish")
        channelOptions.publishCameraTrack = publish
        rtcEngine?.updateChannelMediaOptions(channelOptions)
        if (publish) {
            rtcEngine?.startPreview()
        } else {
            rtcEngine?.stopPreview()
        }
    }

    // switch camera
    fun switchCamera() {
        CovLogger.d(TAG, "switchCamera")
        rtcEngine?.switchCamera()
    }

    fun onAudioDump(enable: Boolean) {
        if (enable) {
            rtcEngine?.setParameters("{\"che.audio.apm_dump\": true}")
        } else {
            rtcEngine?.setParameters("{\"che.audio.apm_dump\": false}")
        }
    }

    fun generatePreDumpFile() {
        rtcEngine?.setParameters("{\"che.audio.start.predump\": true}")
    }

    fun destroy() {
        rtcEngine?.leaveChannel()
        rtcEngine = null
        mediaPlayer = null
        onDeviceAins.reset()
        RtcEngine.destroy()
    }
}
